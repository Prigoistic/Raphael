#!/usr/bin/env python3
"""Check Raphael's structure and repository boundaries without native tooling."""
from pathlib import Path
import json
import plistlib
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
required = [
    'README.md','LICENSE','NOTICE','AGENTS.md','CONTRIBUTING.md','SECURITY.md','CHANGELOG.md','Makefile',
    'docs/architecture.md','docs/development.md','docs/roadmap.md','docs/provenance.md','docs/validation.md',
    '.github/workflows/ci.yml','.github/workflows/macos.yml',
    'apps/macos/AgentSessions.xcodeproj/project.pbxproj',
    'apps/macos/AgentSessions/PersonalSearch/PersonalMemoryIndex.swift',
    'apps/macos/AgentSessions/PersonalSearch/PersonalSearchView.swift',
    'apps/macos/AgentSessions/PersonalSearch/PersonalSearchWindow.swift',
    'apps/macos/AgentSessionsTests/PersonalMemoryIndexTests.swift',
    'apps/macos/AgentSessionsLogicTests','apps/macos/Resources/Fixtures',
    'apps/macos/ThirdParty/DSHZstd',
    'apps/web/index.html','apps/web/package.json','apps/web/scripts/build.mjs',
    'apps/web/tests/archive.test.mjs','apps/web/public/assets/fonts/Alegreya-OFL.txt','apps/web/public/assets/fonts/EMSAllure-OFL.txt',
    'docs/website.md','docs/design/website-direction.md',
]
for relative in required:
    assert (ROOT/relative).exists(), f'Missing required project path: {relative}'
assert 'Copyright (c) 2026 Alexander Malakhov' in (ROOT/'LICENSE').read_text()
assert (ROOT/'LICENSE').read_bytes() == (ROOT/'apps/macos/LICENSE').read_bytes()
assert 'df9c05e7b69791b7a01b2d6632c73e1d3d64c6fe' in (ROOT/'NOTICE').read_text()
with (ROOT/'apps/macos/AgentSessions/Info.plist').open('rb') as stream:
    info = plistlib.load(stream)
assert info['CFBundleName'] == info['CFBundleDisplayName'] == 'Raphael'
assert not info['SUEnableAutomaticChecks'] and not info['SUAutomaticallyUpdate']
assert 'SUFeedURL' not in info
project = (ROOT/'apps/macos/AgentSessions.xcodeproj/project.pbxproj').read_text()
assert 'PRODUCT_BUNDLE_IDENTIFIER = io.github.Prigoistic.Raphael;' in project

docs=[ROOT/'README.md',ROOT/'CONTRIBUTING.md',ROOT/'SECURITY.md']
docs += [p for p in (ROOT/'docs').rglob('*.md') if 'upstream' not in p.relative_to(ROOT/'docs').parts]
links=0
for document in docs:
    for match in re.finditer(r'!?\[[^\]]*\]\(([^)]+)\)',document.read_text()):
        target=match.group(1).split(' "')[0].strip('<>')
        if re.match(r'^[a-z]+:',target) or target.startswith('#'):
            continue
        local=target.split('#',1)[0]
        if not local:
            continue
        path=(document.parent/local).resolve()
        assert path.is_relative_to(ROOT), f'Doc link leaves repository: {target}'
        assert path.exists(), f'Broken link in {document.relative_to(ROOT)}: {target}'
        links+=1

if (ROOT/'.git').exists():
    raw=subprocess.check_output(['git','ls-files','-z','--cached','--others','--exclude-standard'],cwd=ROOT)
    files=[ROOT/p for p in raw.decode().split('\0') if p and ((ROOT/p).exists() or (ROOT/p).is_symlink())]
else:
    files=[p for p in ROOT.rglob('*') if p.is_file()]
for path in files:
    relative=path.relative_to(ROOT)
    assert not any(p in {'node_modules','.deriveddata-tests','.local','mycelium-lab','probe_scan_output','__pycache__'} for p in relative.parts), f'Local/generated data included: {relative}'
    assert '.codex' not in relative.parts and '.superpowers' not in relative.parts, f'Local agent state included: {relative}'
    if path.is_symlink():
        assert path.resolve().is_relative_to(ROOT) and path.exists(), f'Invalid source symlink: {relative}'
    else:
        assert path.stat().st_size < 90*1024*1024, f'Oversized repository artifact: {relative}'
    assert path.name not in {'memories.sqlite','index.db','state.vscdb','.env'}, f'Live index/config included: {relative}'
print(f'Raphael repository valid: {len(required)} required paths, {links} local doc links, {len(files)} source/support files checked.')
