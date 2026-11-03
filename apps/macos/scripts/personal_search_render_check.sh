#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/personal-search-render.XXXXXX")"
output="${1:-$scratch/rendered}"
swiftc -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/PersonalSearch/PersonalMemoryIndex.swift" \
  "$root/AgentSessions/PersonalSearch/PersonalSearchView.swift" \
  "$root/AgentSessions/Utilities/LayoutTokens.swift" \
  "$root/AgentSessions/Utilities/SurfaceTokens.swift" \
  "$root/scripts/tests/PersonalSearchRenderCheck.swift" -o "$scratch/render-check"
"$scratch/render-check" "$output"
