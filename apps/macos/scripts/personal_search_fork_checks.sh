#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/personal-search-fork.XXXXXX")"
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
