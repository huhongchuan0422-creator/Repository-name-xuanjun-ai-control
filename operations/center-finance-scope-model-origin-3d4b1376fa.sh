#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import json
app=Path('/usr/local/lib/xuanjun-customer-center')
rows=json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']
manifest={r['path']:r['sha256'] for r in rows}
def source(n):
    path='scripts/enterprise_'+n+'.py'
    p=app/path
    if p.resolve()!=p:raise SystemExit(125)
    raw=p.read_bytes()
    if sha256(raw).hexdigest()!=manifest.get(path):raise SystemExit(126)
    return raw
i,t=source('inference'),source('transport')
status=0
if sha256(i).hexdigest()!='32622d28cd28c28a4e9776d41eb5fda21703ff4896a97e6fa4eb558d3c9eca1a':status|=1
if sha256(t).hexdigest()!='2f83e62fd446e0a76fc15d0107f9d77b2d5dc3088646e7130bb1d574ccc6c956':status|=2
if b'self.prepaid_wallets=' in i:status|=4
if b'self.pool_bindings=' not in i:status|=8
if b'.pool_sources=' not in t:status|=16
if b'charge_completed_chat(' in i:status|=32
if b'bound_source(' not in i:status|=64
raise SystemExit(status)
PY
