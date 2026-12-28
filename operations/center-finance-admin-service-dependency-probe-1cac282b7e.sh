#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,json,pathlib
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
mf=root/'CUSTOMER_MANIFEST.json'
if mf.resolve()!=mf or not mf.is_file():raise SystemExit(149)
raw=mf.read_bytes()
rows=json.loads(raw)['files']
targets=('scripts/enterprise_case_provider.py','scripts/shop_prices.py')
missing=0
for i,name in enumerate(targets):
 p=root/name
 if p.resolve()!=p or not p.is_file():
  missing|=1<<i
  continue
 body=p.read_bytes()
 records=[r for r in rows if r.get('path')==name]
 if len(records)!=1 or (records[0]['sha256'],records[0]['size'])!=(hashlib.sha256(body).hexdigest(),len(body)):
  missing|=1<<i
  continue
 ast.parse(body)
if raw!=mf.read_bytes():raise SystemExit(149)
if missing:raise SystemExit(160+missing)
print('ADMIN_SERVICE_DEPENDENCIES_OK')
PY
