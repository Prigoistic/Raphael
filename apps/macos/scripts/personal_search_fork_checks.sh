#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/personal-search-fork.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
swiftc -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/Support/AppRuntime.swift" \
  "$root/scripts/tests/PersonalSearchForkRuntimeCheck.swift" -o "$scratch/runtime-check"
python3 - "$root" "$scratch" <<'PY'
from pathlib import Path
import plistlib, sys, shutil
root, scratch = map(Path,sys.argv[1:])
with (root/'AgentSessions/Info.plist').open('rb') as stream:
    info=plistlib.load(stream)
assert 'SUFeedURL' not in info and 'SUPublicEDKey' not in info
assert info['SUEnableAutomaticChecks'] is False and info['SUAutomaticallyUpdate'] is False
assert info['CFBundleIdentifier']=='$(PRODUCT_BUNDLE_IDENTIFIER)'
assert info['CFBundleName']=='Raphael'
assert info['CFBundleExecutable']=='$(EXECUTABLE_NAME)'
assert info['CFBundleIconFile']=='AppIcon'
iconset=root/'AgentSessions/Assets.xcassets/AppIcon.appiconset'
import json, struct
for entry in json.loads((iconset/'Contents.json').read_text())['images']:
    png=(iconset/entry['filename']).read_bytes()
    assert png[:8]==b'\x89PNG\r\n\x1a\n'
    expected=int(entry['size'].split('x')[0])*int(entry['scale'][0])
    assert struct.unpack('>II',png[16:24])==(expected,expected),entry['filename']
assert (root/'AgentSessions/Assets.xcassets/RaphaelMark.imageset/raphael-mark.png').is_file()
project=(root/'AgentSessions.xcodeproj/project.pbxproj').read_text()
assert 'PRODUCT_BUNDLE_IDENTIFIER = com.triada.AgentSessions' not in project
assert 'PRODUCT_BUNDLE_IDENTIFIER = io.github.Prigoistic.Raphael;' in project
for name, identifier in [('fork','io.github.Prigoistic.Raphael'),('other','com.example.Tooling')]:
    content=scratch/f'{name}.app'/'Contents'
    (content/'MacOS').mkdir(parents=True)
    shutil.copy2(scratch/'runtime-check',content/'MacOS/runtime-check')
    with (content/'Info.plist').open('wb') as stream:
        plistlib.dump({'CFBundleIdentifier':identifier,'CFBundleExecutable':'runtime-check','CFBundlePackageType':'APPL'},stream)
print('Fork bundle/update configuration checks passed')
PY
"$scratch/fork.app/Contents/MacOS/runtime-check" application
"$scratch/other.app/Contents/MacOS/runtime-check" hosted
