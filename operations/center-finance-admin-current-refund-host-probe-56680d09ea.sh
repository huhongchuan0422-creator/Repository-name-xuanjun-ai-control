#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib
import json
from pathlib import Path

root = Path('/usr/local/lib/xuanjun-customer-center')
manifest = root / 'CUSTOMER_MANIFEST.json'
css = 'deploy/pr122-customer-center/ui/management/app.css'
payment = 'scripts/stored_service_payment.py'
operation = 'scripts/service_order_refund.py'
paths = {
    css: 'ac13dac910aed7b80e8824d614bdedfff2f72d312de8bc17ae3fba7c4d063216',
    payment: '6594d838413c9334c7fd0d9a4bfa2fbacb0c4d52700fdef0aa825f21e4657b9e',
}

def read(path):
    if path.resolve() != path or not path.is_file():
        raise SystemExit(73)
    return path.read_bytes()

before = read(manifest)
rows = json.loads(before)['files']
for name, expected in paths.items():
    file = read(root / name)
    digest = hashlib.sha256(file).hexdigest()
    actual = [row for row in rows if row.get('path') == name]
    if len(actual) != 1 or (actual[0]['sha256'], actual[0]['size']) != (digest, len(file)):
        raise SystemExit(74)
    if digest != expected:
        raise SystemExit(75 if name == css else 76)
if manifest.read_bytes() != before:
    raise SystemExit(77)
if (root / operation).exists() or any(row.get('path') == operation for row in rows):
    raise SystemExit(78)
PY
