#!/bin/bash
set -euo pipefail
unit=xuanjun-customer-center.service
systemctl is-active --quiet "$unit" || exit 81
pid=$(systemctl show --property MainPID --value "$unit")
test "$pid" -gt 1 || exit 82
base="/proc/$pid/root/run"
dir="$base/credentials/$unit"
test -s "$dir/runtime.json" || exit 83
missing=0
registry="$dir/enterprise-model-finance.json"
inbox="$base/xuanjun-model-receipts"
if ! test -s "$registry" || test -L "$registry" || ! test -f "$registry"; then missing=1; fi
if ! test -d "$inbox" || test -L "$inbox"; then missing=$((missing+2)); fi
test "$(systemctl show --property MainPID --value "$unit")" = "$pid" || exit 84
if ((missing)); then exit $((90+missing)); fi
