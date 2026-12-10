#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/agent-command-line-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
sdk="$(python3 "$root/scripts/build_local_native.py" --print-sdk)"
swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/Services/AgentCommandLine.swift" \
  "$root/AgentSessions/Services/ClaudeSessionOwnership.swift" \
  "$root/scripts/tests/AgentCommandLineChecks.swift" -o "$scratch/checks"
"$scratch/checks" "$root/scripts/tests/fixtures/ps-command-shapes.tsv"
