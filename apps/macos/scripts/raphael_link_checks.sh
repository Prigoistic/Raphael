#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/raphael-link-checks.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
sdk="$(python3 "$root/scripts/build_local_native.py" --print-sdk)"
swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/PersonalSearch/RaphaelLink.swift" \
  "$root/scripts/tests/RaphaelLinkChecks.swift" -o "$scratch/checks"
"$scratch/checks"
