#!/bin/bash
set -eu
cd /usr/local/lib/xuanjun-customer-center
for p in scripts/enterprise_inference.py scripts/enterprise_models.py deploy/pr122-customer-center/ui/management/app.js CUSTOMER_MANIFEST.json; do
test -f "$p"
sha256sum "$p"
done
