#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xj-report-qa01.service || exit 31
systemctl is-active --quiet xj-report-qa01.socket || exit 32
pid=$(systemctl show --value --property MainPID xuanjun-customer-center.service)
test "$pid" -gt 1 || exit 33
root="/proc/$pid/root/run/credentials/xuanjun-customer-center.service"
test -f "$root/runtime.json" || exit 34
test -f "$root/enterprise-model.json" || exit 35
for n in ca client key;do test -f "$root/enterprise-model-$n.pem" || exit 36;done
