#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/raphael-api-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
sdk="$(python3 "$root/scripts/build_local_native.py" --print-sdk)"
swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/PersonalSearch/PersonalMemoryIndex.swift" \
  "$root/AgentSessions/LocalAPI/LocalAPIModels.swift" \
  "$root/AgentSessions/LocalAPI/LocalAPIExportPolicy.swift" \
  "$root/AgentSessions/LocalAPI/LocalAPIHTTP.swift" \
  "$root/AgentSessions/LocalAPI/LocalAPIService.swift" \
  "$root/scripts/tests/LocalAPIChecks.swift" -o "$scratch/checks"
"$scratch/checks" "$@"
