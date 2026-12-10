#!/usr/bin/env bash
# Renders the conversation reader from the local build's testable module against
# a fictional session, checks its layout, and writes light/dark PNGs.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
build="$(cd "$root/../.." && pwd)/.local/native-spm/build"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/transcript-reader-render.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
output="${1:-$root/../../.local/reader-render}"
sdk="$(python3 "$root/scripts/build_local_native.py" --print-sdk)"
python3 "$root/scripts/build_local_native.py" --compile-only
objects="$build/out/Intermediates.noindex/RaphaelLocal.build/Debug/AgentSessions-p.build/Objects-normal/arm64"
products="$build/out/Products/Debug"
ld -r -arch arm64 -unexported_symbol _main "$objects/AgentSessionsApp.o" -o "$scratch/AgentSessionsApp.o"
tr ' ' '\n' < "$objects/AgentSessions.LinkFileList" | grep -v '^$' | grep -v '/AgentSessionsApp\.o$' > "$scratch/objects.txt"
echo "$scratch/AgentSessionsApp.o" >> "$scratch/objects.txt"
swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  -I "$objects" -I "$products" -F "$products" \
  -Xcc -fmodule-map-file="$build/checkouts/swift-cmark/src/include/module.modulemap" -Xcc -I"$build/checkouts/swift-cmark/src/include" \
  -Xcc -fmodule-map-file="$build/checkouts/swift-cmark/extensions/include/module.modulemap" -Xcc -I"$build/checkouts/swift-cmark/extensions/include" \
  -Xcc -fmodule-map-file="$build/checkouts/swift-markdown/Sources/CAtomic/include/module.modulemap" \
  -Xcc -fmodule-map-file="$build/out/Intermediates.noindex/GeneratedModuleMaps/libzstd.modulemap" \
  "$root/scripts/tests/TranscriptReaderRenderCheck.swift" @"$scratch/objects.txt" \
  -framework Sparkle -lsqlite3 -Xlinker -rpath -Xlinker "$products" -o "$scratch/reader-render"
"$scratch/reader-render" "$output"
