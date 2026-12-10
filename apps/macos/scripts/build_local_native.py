#!/usr/bin/env python3
"""Build a local Raphael.app with SwiftPM and the installed Apple SDK."""
from pathlib import Path
import argparse
import datetime
import json
import plistlib
import re
import shutil
import subprocess

NATIVE = Path(__file__).resolve().parents[1]
REPOSITORY = NATIVE.parents[1]


def selected_sdk(explicit=None):
    if explicit:
        sdk = Path(explicit).resolve()
    else:
        developer = subprocess.check_output(['xcode-select', '-p'], text=True).strip()
        compatible = Path('/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk')
        # The CLT 27 SDK declares SwiftUI macros whose plugins ship with Xcode.
        # The separately installed 26.5 SDK works with this Swift toolchain.
        if developer == '/Library/Developer/CommandLineTools' and compatible.is_dir():
            sdk = compatible.resolve()
        else:
            sdk = Path(subprocess.check_output(['xcrun', '--sdk', 'macosx', '--show-sdk-path'], text=True).strip()).resolve()
    if not sdk.is_dir():
        raise RuntimeError(f'Apple SDK not found: {sdk}')
    return sdk


def without_editor_previews(text):
    """Exclude freestanding editor previews in the build copy, preserving app code."""
    lines = text.splitlines(keepends=True)
    output, index = [], 0
    while index < len(lines):
        if not lines[index].startswith('#Preview'):
            output.append(lines[index])
            index += 1
            continue
        output.append('#if !SWIFT_PACKAGE\n')
        depth, seen = 0, False
        while index < len(lines):
            line = lines[index]
            output.append(line)
            depth += line.count('{') - line.count('}')
            seen = seen or '{' in line
            index += 1
            if seen and depth == 0:
                break
        if not seen or depth != 0:
            raise RuntimeError('Could not identify an editor preview boundary.')
        output.append('#endif\n')
    return ''.join(output)


def prepare(work):
    marker = work / '.raphael-local-build'
    if work.exists() and any(work.iterdir()) and not marker.is_file():
        raise RuntimeError(f'Unrecognised build folder: {work}')
    work.mkdir(parents=True, exist_ok=True)
    marker.write_text('Raphael generated local build inputs.\n')
    sources = []
    for source in sorted((NATIVE / 'AgentSessions').rglob('*.swift')):
        relative = source.relative_to(NATIVE / 'AgentSessions')
        destination = work / 'Sources/AgentSessions' / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        text = without_editor_previews(source.read_text())
        if not destination.exists() or destination.read_text() != text:
            destination.write_text(text)
        sources.append(relative.as_posix())
    shutil.copytree(NATIVE / 'ThirdParty/DSHZstd', work / 'Dependencies/DSHZstd', dirs_exist_ok=True)
    lock = work / 'Package.resolved'
    if not lock.exists():
        shutil.copy2(NATIVE / 'scripts/native-local-Package.resolved', lock)
    manifest = '''// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "RaphaelLocal",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "AgentSessions", targets: ["AgentSessions"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.8.0"),
        .package(url: "https://github.com/apple/swift-markdown.git", revision: "f339d8afd712d1e2e207719b163d2003f7a91a36"),
        .package(path: "Dependencies/DSHZstd")
    ],
    targets: [.executableTarget(
        name: "AgentSessions",
        dependencies: [.product(name: "Sparkle", package: "Sparkle"), .product(name: "Markdown", package: "swift-markdown"), .product(name: "libzstd", package: "DSHZstd")],
        path: "Sources/AgentSessions",
        exclude: EXCLUDES,
        sources: SOURCES,
        linkerSettings: [.linkedLibrary("sqlite3"), .linkedFramework("AppKit"), .linkedFramework("SwiftUI")]
    )]
)
'''.replace('SOURCES', json.dumps(sources, indent=8)).replace('EXCLUDES', json.dumps([
        name for name in ['Assets.xcassets', 'Info.plist', 'AgentSessions.entitlements', 'Resources', 'Analytics/README.md']
        if (work / 'Sources/AgentSessions' / name).exists()
    ]))
    package = work / 'Package.swift'
    if not package.exists() or package.read_text() != manifest:
        package.write_text(manifest)
    return sources


def localized_tables(catalog, resources):
    data = json.loads(catalog.read_text())
    languages = {data['sourceLanguage']}
    languages.update(language for item in data['strings'].values() for language in item.get('localizations', {}))
    for language in languages:
        values, plurals = {}, {}
        for key, entry in data['strings'].items():
            unit = entry.get('localizations', {}).get(language, {})
            if 'stringUnit' in unit:
                values[key] = unit['stringUnit']['value']
            elif 'plural' in unit.get('variations', {}):
                forms = {name: value['stringUnit']['value'] for name, value in unit['variations']['plural'].items()}
                template = forms.get('other', key)
                match = re.search(r'%(?P<position>\d+\$)?(?P<type>ll[diu]|l[diu]|[diu])', template)
                if match:
                    selector = '%' + (match['position'] or '') + '#@quantity@'
                    format_key = template[:match.start()] + selector + template[match.end():]
                    plurals[key] = {'NSStringLocalizedFormatKey': format_key, 'quantity': {'NSStringFormatSpecTypeKey': 'NSStringPluralRuleType', 'NSStringFormatValueTypeKey': match['type'], **forms}}
                else:
                    values[key] = template
            elif language == data['sourceLanguage']:
                values[key] = key
        folder = resources / f'{language}.lproj'
        folder.mkdir(exist_ok=True)
        (folder / f'{catalog.stem}.strings').write_bytes(plistlib.dumps(values, fmt=plistlib.FMT_BINARY))
        if plurals:
            (folder / f'{catalog.stem}.stringsdict').write_bytes(plistlib.dumps(plurals))


def package_app(work, destination):
    if destination.exists():
        raise RuntimeError(f'Output already exists; choose a new path: {destination}')
    candidates = list((work / 'build').glob('**/Products/Debug/AgentSessions'))
    candidates += list((work / 'build').glob('*/debug/AgentSessions'))
    if len(candidates) != 1:
        raise RuntimeError(f'Expected one native executable; found {len(candidates)}')
    products = candidates[0].parent
    contents = destination / 'Contents'
    resources = contents / 'Resources'
    for folder in [contents / 'MacOS', contents / 'Frameworks', resources]:
        folder.mkdir(parents=True, exist_ok=True)
    executable = contents / 'MacOS/Raphael'
    shutil.copy2(candidates[0], executable)
    frameworks = list(products.glob('Sparkle.framework')) or list((work / 'build/artifacts').glob('**/macos-arm64_x86_64/Sparkle.framework'))
    if len(frameworks) != 1:
        raise RuntimeError('Could not identify the Sparkle framework.')
    shutil.copytree(frameworks[0], contents / 'Frameworks/Sparkle.framework', symlinks=True)
    info = plistlib.loads((NATIVE / 'AgentSessions/Info.plist').read_bytes())
    info.update(CFBundleExecutable='Raphael', CFBundleIconFile='AppIcon', CFBundleIdentifier='io.github.Prigoistic.Raphael', CFBundleShortVersionString='0.1.0', CFBundleVersion='2', CFBundleDevelopmentRegion='en', NSHighResolutionCapable=True, LSMinimumSystemVersion='14.0')
    (contents / 'Info.plist').write_bytes(plistlib.dumps(info))
    for source in (NATIVE / 'AgentSessions/Resources').iterdir():
        if source.suffix == '.xcstrings':
            localized_tables(source, resources)
        elif source.is_dir():
            shutil.copytree(source, resources / source.name, symlinks=True)
        else:
            shutil.copy2(source, resources / source.name)
    for asset in (NATIVE / 'AgentSessions/Assets.xcassets').iterdir():
        if not asset.is_dir():
            continue
        metadata = json.loads((asset / 'Contents.json').read_text())
        entries = [item for item in metadata.get('images', metadata.get('data', [])) if item.get('filename')]
        if not entries:
            continue
        selected = max(entries, key=lambda item: (int(str(item.get('scale', '1x')).replace('x', '')), int(item.get('size', '0x0').split('x')[0])))
        source = asset / selected['filename']
        shutil.copy2(source, resources / f'{asset.stem}{source.suffix}')
        shutil.copy2(source, resources / source.name)
    iconset = work / 'Raphael.iconset'
    iconset.mkdir(exist_ok=True)
    for source in (NATIVE / 'AgentSessions/Assets.xcassets/AppIcon.appiconset').glob('*.png'):
        shutil.copy2(source, iconset / source.name)
    subprocess.run(['/usr/bin/iconutil', '-c', 'icns', '-o', str(resources / 'AppIcon.icns'), str(iconset)], check=True)
    for name in ['LICENSE', 'README.md']:
        shutil.copy2(NATIVE / name, resources / name)
    shutil.copy2(work / 'Package.resolved', resources / 'Package.resolved')
    (resources / 'LOCAL-DEVELOPMENT-BUILD.txt').write_text('Local SwiftPM development build. Xcode editor previews are excluded.\nImage assets and localized string tables are bundled without the Xcode catalog compiler.\nNot a notarized distribution release; catalog-only chart colours may differ.\n')
    subprocess.run(['install_name_tool', '-add_rpath', '@executable_path/../Frameworks', str(executable)], check=True)
    subprocess.run(['codesign', '--force', '--deep', '--sign', '-', str(destination)], check=True)
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(destination)], check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk')
    parser.add_argument('--print-sdk', action='store_true')
    parser.add_argument('--prepare-only', action='store_true')
    parser.add_argument('--compile-only', action='store_true', help='build the module without packaging an app')
    parser.add_argument('--work-directory', type=Path, default=REPOSITORY / '.local/native-spm')
    parser.add_argument('--output', type=Path)
    parser.add_argument('--jobs', type=int, default=4)
    args = parser.parse_args()
    sdk = selected_sdk(args.sdk)
    if args.print_sdk:
        print(sdk)
        return
    if args.jobs < 1:
        parser.error('--jobs must be positive')
    work = args.work_directory.resolve()
    sources = prepare(work)
    print(f'Building {len(sources)} native app source files with {sdk.name}', flush=True)
    if args.prepare_only:
        return
    subprocess.run(['swift', 'build', '--package-path', str(work), '--scratch-path', str(work / 'build'), '--disable-sandbox', '--force-resolved-versions', '--sdk', str(sdk), '-j', str(args.jobs)], check=True)
    if args.compile_only:
        return
    stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S')
    destination = args.output or REPOSITORY / '.local/apps' / stamp / 'Raphael.app'
    package_app(work, destination.resolve())
    print(f'Raphael app: {destination.resolve()}')


if __name__ == '__main__':
    main()
