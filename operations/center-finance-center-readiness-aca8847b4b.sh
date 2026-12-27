#!/bin/bash
set -eu
unit=xuanjun-customer-center.service
systemctl is-active --quiet "$unit" || exit 94
dir="/run/credentials/$unit"
test -d "$dir" || exit 95
for part in .json -ca.pem -client.pem -key.pem; do
    f="$dir/enterprise-model$part"
    test -f "$f" && test -s "$f" && test ! -L "$f" || exit 96
done
exit 0
