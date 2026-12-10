#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/personal-search-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
# The checks and compiler cache live outside the repository and never touch live memories.
swiftc -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/PersonalSearch/PersonalMemoryIndex.swift" \
  "$root/scripts/tests/PersonalMemoryIndexChecks.swift" -o "$scratch/checks"
"$scratch/checks"
