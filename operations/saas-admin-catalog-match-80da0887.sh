#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads
root=Path('/usr/local/lib/xuanjun-customer-center')
rows={row['path']:row['sha256'] for row in loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
names=('app.js','app.css','index.html')
for index,(name,expected) in enumerate(zip(names,('0fe1b3012c3e7a1a368d98ac88e7c418f5af958271a19bd68a69a6b54a1e7fa9','ec0da8cc047f9f767d6cf6c37d3366a21f76fe47d451e3532882d16430885604','557050643b4718dbf40f87d308e083630ebfca8b7a328a4e1ad6c8d5700581f6'))):
    path='deploy/pr122-customer-center/ui/management/'+name
    digest=sha256((root/path).read_bytes()).hexdigest()
    if digest != rows.get(path): raise SystemExit(111+index)
    if digest != expected: raise SystemExit(121+index)
PY
