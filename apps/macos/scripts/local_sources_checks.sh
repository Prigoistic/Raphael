#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/raphael-local-sources.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
# Execute the actual activation methods with spies at the service boundary.
# Full model dependencies are covered by the native app build; no CLI is run.
python3 - "$root" "$scratch" <<'PYCODE'
from pathlib import Path
import sys
root, scratch = map(Path, sys.argv[1:])
classes=[]
for name,path,fields in [
 ('CodexActivationBoundary','CodexStatus/CodexStatusService.swift','var quotaFetchIssue: String? = "legacy"'),
 ('ClaudeActivationBoundary','ClaudeStatus/ClaudeUsageModel.swift','var loginRequired = true; var setupRequired = true; var unavailableMessage: String? = "legacy"; var transientReason: String? = "legacy"')
]:
 text=(root/'AgentSessions'/path).read_text()
 signature='    func setEnabled(_ enabled: Bool)'
 assert text.count(signature)==1
 start=text.index(signature);opening=text.index('{',start);end=opening+1;depth=1
 while depth:
  if text[end]=='{':depth+=1
  elif text[end]=='}':depth-=1
  end+=1
 method=text[start:end]
 classes.append('final class '+name+' {\nvar isEnabled=false; var authStatus: String?="expired"; var isUpdating=true; var starts=0; var stops=0\n'+fields+'\nfunc start(){starts += 1}\nfunc stop(){stops += 1}\n'+method+'\n}')
(scratch/'ActivationBoundaries.swift').write_text('import Foundation\n'+'\n'.join(classes))
PYCODE
swiftc -swift-version 5 -parse-as-library -module-cache-path "$scratch/modules" \
  "$root/AgentSessions/Support/AppRuntime.swift" \
  "$scratch/ActivationBoundaries.swift" \
  "$root/scripts/tests/LocalSourcesChecks.swift" -o "$scratch/local-check"
"$scratch/local-check"
