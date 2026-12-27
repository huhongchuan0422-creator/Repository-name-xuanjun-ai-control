#!/bin/bash
set -euo pipefail
unit=xuanjun-customer-center.service
systemctl is-active --quiet "$unit" || exit 81
pid=$(systemctl show --property MainPID --value "$unit")
test "$pid" -gt 1 || exit 82
dir="/proc/$pid/root/run/credentials/$unit"
test -d "$dir" && test -s "$dir/runtime.json" || exit 83
missing=0
for suffix in .json -ca.pem -client.pem -key.pem; do
    file="$dir/enterprise-model$suffix"
    missing=$((missing*2))
    if ! test -f "$file" || ! test -s "$file" || test -L "$file"; then
        missing=$((missing+1))
    fi
done
test "$(systemctl show --property MainPID --value "$unit")" = "$pid" || exit 84
if ((missing)); then exit $((90+missing)); fi
