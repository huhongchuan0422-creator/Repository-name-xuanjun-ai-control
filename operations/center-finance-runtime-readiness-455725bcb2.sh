#!/bin/bash
set -eu
# Presence only. Do not dump configuration, process environment or file contents.
unit=xuanjun-enterprise-api.service
systemctl is-active --quiet "$unit" || exit 91
dir="/run/credentials/$unit"
test -d "$dir" || exit 92
for part in .json -ca.pem -client.pem -key.pem; do
    f="$dir/enterprise-model$part"
    test -f "$f" && test -s "$f" && test ! -L "$f" || exit 93
done
systemctl is-active --quiet xuanjun-customer-center.service || exit 94
exit 0
