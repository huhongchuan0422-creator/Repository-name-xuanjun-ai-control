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
for i,k in enumerate(sorted(m['unchanged'])):
    if k not in rows:sys.exit(91+i)
    h=sha(env['safe'](root/k))
    if h!=rows[k]['sha256']:sys.exit(101+i)
    if h!=m['unchanged'][k]:sys.exit(111+i)
for i,k in enumerate(sorted(env['ADDED'])):
    if k in rows or (root/k).exists():
        if k in rows and sha(env['safe'](root/k))==rows[k]['sha256']==m['after'][k]:sys.exit(121+i)
        sys.exit(131+i)
fcntl.flock(fd,fcntl.LOCK_UN)
def need(ok,msg):
    if not ok:
        keys=['ZIP','STATE','DUPLICATE','SCOPE','BAD_ARTIFACT','MISSING','MANIFEST','DEPENDENCY','DRIFT','BAD_PATH','DB_PATH','PROFILE','COLLISION']
        sys.exit(150+keys.index(msg) if msg in keys else 191)
env['need']=need
env['deploy']('preflight',pin,raw)
PY
