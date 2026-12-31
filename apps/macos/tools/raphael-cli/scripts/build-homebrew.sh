#!/bin/bash
# Package the existing universal Mac app with a universal CLI and its embedded skills.
set -euo pipefail
app="${1:?Pass the absolute path to the released Raphael.app}"
out="${2:?Pass the absolute output zip path}"
cd "$(dirname "$0")/.."
. scripts/env.sh
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/package"
codesign --verify --deep --strict "$app"
ditto "$app" "$stage/package/Raphael.app"
for arch in arm64 x86_64; do
    flags=(-c release --triple "$arch-apple-macosx14.0" --product raphael)
    swift build "${flags[@]}"
    bin="$(swift build "${flags[@]}" --show-bin-path)"
    cp "$bin/raphael" "$stage/$arch"
    strip -S "$stage/$arch"
done
cli="$stage/package/raphael"
lipo -create "$stage/arm64" "$stage/x86_64" -output "$cli"
codesign --force --sign - "$cli"
codesign --verify --strict "$cli"
lipo "$cli" -archs
lipo "$cli" -verify_arch x86_64
lipo "$cli" -verify_arch arm64
"$cli" --help | grep 'raphael setup'
ditto -c -k --norsrc "$stage/package" "$out"
shasum -a 256 "$out"
