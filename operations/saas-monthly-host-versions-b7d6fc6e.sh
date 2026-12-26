#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import io,zipfile,fcntl,hashlib,json,sys
pin='b7d6fc6e88f91812ca02e4dba6293f1ba79f65617ecea9aa6bd07c88f4b8e0a9'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
raw=p.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert p.resolve()==p and sha(raw)==pin
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    m=json.loads(z.read('patch.json'))
    env={}
    exec(compile(z.read('deploy.py'),'deployment','exec'),env)
fd=env['LOCK'].open('rb')
fcntl.flock(fd,fcntl.LOCK_SH|fcntl.LOCK_NB)
root=env['APP']
rows={r['path']:r for r in json.loads(env['safe'](root/'CUSTOMER_MANIFEST.json'))['files']}
matches=[]
variants={'scripts/community_mini_host_config.py': ['84192bb0c950744a0a14366901c0aae45dee85e3b8eba3d50a9743fa4d9674e3', 'f0601a8ff98b5ab31d66d8361ea1a88889b9403d59d44c0b7e50c4048abcca07', 'd308248892e1ef54a63e1ae89c43d5e79b090b938d7b4226ac0af282342659c2'], 'scripts/community_saas_fulfillment.py': ['0cd73d66786f5da32006233e9eb1e6dc52ab198ce49169fe7e1d406a3abe5e68', 'd89d9b33f1aba4b154ccaf4ff724f51827d372186c9b1bd739ce40ac171f233d', '154b41a730b403fd7f8d6b3f5327b8b26c9098a7cd494c942e13b75d1a8dcf1b']}
for i,k in enumerate(sorted(m['unchanged'])):
    if k not in rows:sys.exit(91+i)
    h=sha(env['safe'](root/k))
    if h!=rows[k]['sha256']:sys.exit(101+i)
    if k in variants:
        matches.append(variants[k].index(h) if h in variants[k] else 3)
    elif h!=m['unchanged'][k]:sys.exit(111+i)
for i,k in enumerate(sorted(env['ADDED'])):
    if k in rows or (root/k).exists():
        if k in rows and sha(env['safe'](root/k))==rows[k]['sha256']==m['after'][k]:sys.exit(121+i)
        sys.exit(131+i)
assert len(matches)==2
if not all(sha(env['safe'](root/k))==rows[k]['sha256']==v for k,v in m['before'].items()):sys.exit(158)
if matches==[0,0]:sys.exit(0)
sys.exit(170+matches[0]+4*matches[1])
PY
