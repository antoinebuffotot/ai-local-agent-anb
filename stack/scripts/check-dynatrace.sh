#!/bin/bash
# Check that the VM (and the VS Code container) can reach a Dynatrace SaaS tenant.
#   scripts/check-dynatrace.sh <tenant-id | <id>.live.dynatrace.com | <id>.apps.dynatrace.com | https://...>
# Needs outbound HTTPS (443) only. Exit code = number of failed checks.
t="${1:-${DT_TENANT:-}}"
[ -z "$t" ] && { echo "usage: $0 <tenant id or host>"; exit 2; }
t="${t#https://}"; t="${t%%/*}"; id="${t%%.*}"
hosts=("$id.apps.dynatrace.com" "$id.live.dynatrace.com" "sso.dynatrace.com")
fail=0
check() {  # name, command...
  local name=$1; shift
  if "$@" >/dev/null 2>&1; then printf '  OK   %s\n' "$name"; else printf '  FAIL %s\n' "$name"; fail=$((fail+1)); fi
}
echo "== from the VM"
for h in "${hosts[@]}"; do
  check "DNS   $h" getent hosts "$h"
  check "HTTPS $h" curl -s -o /dev/null --connect-timeout 10 -m 20 "https://$h/"
done
if docker ps --format '{{.Names}}' 2>/dev/null | grep -qx vscode; then
  echo "== from the vscode container"
  for h in "${hosts[@]}"; do
    check "HTTPS $h" docker exec vscode curl -s -o /dev/null --connect-timeout 10 -m 20 "https://$h/"
  done
fi
[ "$fail" = 0 ] && echo "Dynatrace SaaS reachable" || echo "$fail check(s) failed: look at the NSG outbound rules / corporate proxy / DNS"
exit "$fail"
