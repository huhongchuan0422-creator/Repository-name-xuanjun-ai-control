#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib
import json
from pathlib import Path

root = Path('/usr/local/lib/xuanjun-customer-center')
manifest = root / 'CUSTOMER_MANIFEST.json'
ui = 'deploy/pr122-customer-center/ui/management/app.js'
paths = {
    ui: '2ff92503174521a77862e0b24ba9b8da1e39f058ff331458beaf61603f159412',
    'scripts/model_dispatch.py': '8de6cef9241e69cec1bd06dcd787e3b31d18e0d9fdf01cabbb007ec34a94fe31',
    'scripts/pool_sources.py': 'de7e652cbd0cc487a983f4422070d9d91aa990430c5eec0713c4c4be3a8f3a2f',
    'scripts/pool_gateway.py': '98809f32b65a4cfc9b055d4757bcdf6d45a5a592cd18b846852cfb1d858f138f',
    'scripts/pool_openai.py': 'dd06ebe3eb6c8cb2ced29e990a8ef9e3ea284ea08975e02c175df33bea51eff0',
    'scripts/admin_step.py': 'a13f6ee100602eeace21d4acda969ff9b55e2dd5ab9c340d38518f62a5efb8d5',
    'scripts/quota_pool.py': '2d781389189b0cfe54357597f68cb3dc2db2dea5226898d08ea14e15b154eef6',
    'scripts/pr122_customer_http.py': '30d0686500bfd55120529d591eeac950d7ae923ee19d8cd9c3c6961da3bd5f67',
}

def read(path, code):
    if path.resolve() != path or not path.is_file():
        raise SystemExit(code)
    return path.read_bytes()

before = read(manifest, 80)
rows = json.loads(before)['files']
for index, (name, expected) in enumerate(paths.items()):
    data = read(root / name, 81 + index)
    checksum = hashlib.sha256(data).hexdigest()
    actual = [row for row in rows if row.get('path') == name]
    if len(actual) != 1 or (actual[0]['sha256'], actual[0]['size']) != (checksum, len(data)):
        raise SystemExit(90 + index)
    if checksum != expected:
        raise SystemExit(100 + index)
if read(manifest, 108) != before:
    raise SystemExit(108)
PY
