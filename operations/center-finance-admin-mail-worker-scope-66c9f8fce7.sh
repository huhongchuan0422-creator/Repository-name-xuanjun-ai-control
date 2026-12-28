#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,json
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
name='scripts/community_mail_delivery.py'
p=app/name
assert p.resolve()==p and p.is_file()
raw=p.read_bytes()
h=hashlib.sha256(raw).hexdigest()
row=next(x for x in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files'] if x['path']==name)
state=0
if row['sha256']==h and row['size']==len(raw):state|=1
if h=='d645671a3911108e2c779da01eabb8caee8ab0cc1ff90217ef316c1511db58a4':state|=2
for node in ast.walk(ast.parse(raw)):
    if isinstance(node,ast.Subscript) and isinstance(node.value,ast.Dict):
        keys={k.value for k in node.value.keys if isinstance(k,ast.Constant) and isinstance(k.value,str)}
        if {'price','grant','bind-authenticator'}<=keys and 'pool_account' not in keys:
            state|=4
raise SystemExit(190+state)
PY
