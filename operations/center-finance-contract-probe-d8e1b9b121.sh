#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,sys
app=P('/usr/local/lib/xuanjun-customer-center')
scope='deploy/pr122-customer-center/'
manifest=json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())
rows={r['path']:r for r in manifest['files']}
code=80
for i,file in enumerate(('admin_step.py','enterprise_accounts.py','enterprise_ledger.py')):
    name=scope+'scripts/'+file
    path=app/name
    if path.is_file():code|=0
    code+=(1<<i) if path.is_file() else 0
    if name in rows and path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest()==rows[name]['sha256']:
        code+=1<<(i+3)
js=app/(scope+'ui/management/app.js')
if b'enterprise_business_summary' in js.read_bytes():
    code+=64
sys.exit(code)
PY
