#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,json,os
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
index={r['path']:r['sha256'] for r in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
key='scripts/center_stored.py'
file=app/key
if file.resolve()!=file or not file.is_file():raise SystemExit(120)
data=file.read_bytes()
h=hashlib.sha256(data).hexdigest()
if h!=index.get(key):raise SystemExit(121)
mask=0
if h!='3e3950fc3710dece28da34d2d25f565f1be101f3810b34186f5b1c9d6f9948af':mask|=1
names={n.name for n in ast.parse(data).body if isinstance(n,ast.FunctionDef)}
if 'authorize_chat_wallet' not in names:mask|=2
if 'charge_completed_chat' not in names:mask|=4
root=Path('/run/credentials/xuanjun-customer-center.service')
for bit,suffix in enumerate(('.json','-ca.pem','-client.pem','-key.pem'),3):
    p=root/('enterprise-model'+suffix)
    if not p.is_file() or p.is_symlink() or not p.stat().st_size:mask|=1<<bit
raise SystemExit(mask)
PY
