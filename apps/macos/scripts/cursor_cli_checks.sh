#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/cursor-cli-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
swiftc -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/Utilities/BoundedProcessWait.swift" \
  "$root/AgentSessions/Resume/CommandExecutor.swift" \
  "$root/AgentSessions/Cursor/CursorCLIEnvironment.swift" \
  "$root/scripts/tests/CursorCLINameCheck.swift" -o "$scratch/checks"
"$scratch/checks"
