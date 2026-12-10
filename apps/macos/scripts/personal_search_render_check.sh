#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/personal-search-render.XXXXXX")"
trap 'rm -rf "$scratch/modules" "$scratch/render-check"' EXIT
output="${1:-$scratch/rendered}"
sdk="$(python3 "$root/scripts/build_local_native.py" --print-sdk)"
# Compile the actual notch model/root/host, isolating its legacy quota-only wing helpers.
python3 - "$root" "$scratch" <<'PYCODE'
from pathlib import Path
import sys
root, scratch = map(Path, sys.argv[1:])
source = (root / 'AgentSessions/QuotaStrip/QuotaStripView.swift').read_text()
root_view = source[:source.index('/// Collapsed wings')]
host = source[source.index('final class QuotaStripHostingView'):]
wing_stub = 'struct QuotaStripWings: View { var model: QuotaStripModel; var body: some View { EmptyView() } }'
(scratch / 'NotchRoot.swift').write_text(root_view + '\n' + wing_stub + '\n' + host)
PYCODE
swiftc -sdk "$sdk" -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/PersonalSearch/PersonalMemoryIndex.swift" \
  "$root/AgentSessions/PersonalSearch/PersonalSearchView.swift" \
  "$root/AgentSessions/PersonalSearch/SessionShare.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraph.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphStore.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphLayout.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphSimulation.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelGraphView.swift" \
  "$root/AgentSessions/PersonalSearch/RaphaelLocalGraphView.swift" \
  "$root/AgentSessions/Utilities/RaphaelNib.swift" \
  "$root/AgentSessions/Utilities/RaphaelType.swift" \
  "$root/AgentSessions/Views/RaphaelWordmark.swift" \
  "$root/AgentSessions/Utilities/LayoutTokens.swift" \
  "$root/AgentSessions/Utilities/SurfaceTokens.swift" \
  "$root/AgentSessions/QuotaStrip/QuotaStripGeometry.swift" \
  "$root/AgentSessions/QuotaStrip/NotchShape.swift" \
  "$scratch/NotchRoot.swift" \
  "$root/scripts/tests/PersonalSearchRenderCheck.swift" -o "$scratch/render-check"
"$scratch/render-check" "$output" "$root/AgentSessions/Resources/Fonts"
