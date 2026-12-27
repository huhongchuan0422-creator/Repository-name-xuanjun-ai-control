#!/bin/bash
set -eu
v=0
for unit in $(systemctl list-units 'actions.runner.*' --state=running --no-legend --plain | awk '{print $1}'); do
 u=$(systemctl show "$unit" --property=User --value)
 [ -n "$u" ] && [ "$u" != root ] || continue
 v=$((v|1))
 if runuser -u "$u" -- test -r /usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_core.py; then v=$((v|2));fi
 if runuser -u "$u" -- test -x /usr/local/lib/xuanjun-customer-runtime/venv/bin/python; then v=$((v|4));fi
 if runuser -u "$u" -- test -r /etc/xuanjun-customer-center/runtime.json; then v=$((v|8));fi
 if runuser -u "$u" -- unshare -Urn true 2>/dev/null; then v=$((v|16));fi
 if runuser -u "$u" -- /usr/bin/python3 -IB -c "import cryptography" 2>/dev/null; then v=$((v|32));fi
done
exit $((80+v))