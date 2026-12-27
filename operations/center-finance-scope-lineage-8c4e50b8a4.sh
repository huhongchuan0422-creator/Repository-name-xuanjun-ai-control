#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import json
old='c095673b725514f81eb949172f0892524f280a79b0560b3dabebdd37e40d0282'
root=Path('/usr/local/lib/xuanjun-customer-center')
base=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('admin-'+old)
if not (base/'plan').is_file():raise SystemExit(110)
if (base/'pending').exists():raise SystemExit(111)
plan=json.loads((base/'plan').read_bytes())
if plan['pin']!=old:raise SystemExit(112)
def digest(p):
    if p.resolve()!=p:raise SystemExit(113)
    return sha256(p.read_bytes()).hexdigest() if p.is_file() else None
diff=[k for k,v in plan['after'].items() if digest(root/k)!=v]
if diff:
    raise SystemExit(10 if diff==['CUSTOMER_MANIFEST.json'] else 11)
proof={digest(p) for p in base.glob('before-*')}
if any(v and v not in proof for v in plan['before'].values()):raise SystemExit(114)
rows=json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']
recorded={r['path']:r['sha256'] for r in rows}
for i,k in enumerate(('enterprise_inference','enterprise_transport','quota_pool','enterprise_models','enterprise_chats')):
    name='scripts/'+k+'.py'
    if not recorded.get(name) or digest(root/name)!=recorded[name]:raise SystemExit(20+i)
raise SystemExit(0)
PY
