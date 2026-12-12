#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/personal-search-render.XXXXXX")"
trap 'rm -rf "$scratch/modules" "$scratch/render-check"' EXIT
output="${1:-$scratch/rendered}"
sdk="$(python3 "$root/scripts/build_local_native.py" --print-sdk)"
swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/PersonalSearch/PersonalMemoryIndex.swift" \
  "$root/AgentSessions/PersonalSearch/PersonalSearchView.swift" \
  "$root/AgentSessions/PersonalSearch/SessionShare.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraph.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphStore.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphLayout.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphSimulation.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphView.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelInspector.swift" \
  "$root/AgentSessions/Utilities/RaphaelWing.swift" \
  "$root/AgentSessions/Utilities/SourceLine.swift" \
  "$root/AgentSessions/Views/RaphaelMark.swift" \
  "$root/AgentSessions/Utilities/LayoutTokens.swift" \
  "$root/AgentSessions/Utilities/SurfaceTokens.swift" \
  "$root/scripts/tests/PersonalSearchRenderCheck.swift" -o "$scratch/render-check"
"$scratch/render-check" "$output"
