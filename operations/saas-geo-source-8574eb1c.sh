#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import json,hashlib,io,zipfile,sys,fcntl
from pathlib import Path
pin='8574eb1c15fc07637e31f6972ebbccdbd0a2025308d272e6bcf337ee7762a1a2'
z=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert z.resolve()==z and z.is_file()
raw=z.read_bytes()
assert hashlib.sha256(raw).hexdigest()==pin
env={}
with zipfile.ZipFile(io.BytesIO(raw)) as f:
    spec=json.loads(f.read('patch.json'))
    exec(compile(f.read('deploy.py'),'installer','exec'),env)
fd=env['LOCK'].open('rb')
fcntl.flock(fd,fcntl.LOCK_SH|fcntl.LOCK_NB)
root=env['APP']
mf=json.loads(env['safe'](root/'CUSTOMER_MANIFEST.json'))
rows={r['path']:r for r in mf['files']}
for i,(name,pin0) in enumerate(sorted({**spec['before'],**spec['unchanged']}.items())):
    if name not in rows:sys.exit(60+i)
    if not (root/name).is_file():sys.exit(80+i)
    b=env['safe'](root/name)
    if env['sha'](b)!=rows[name]['sha256'] or len(b)!=rows[name]['size']:sys.exit(100+i)
    if env['sha'](b)!=pin0:sys.exit(120+i)
if (root/env['EXTRA']).exists() or env['EXTRA'] in rows:sys.exit(150)
fcntl.flock(fd,fcntl.LOCK_UN)
def validate(ok,msg):
    if ok:return
    keys=['ZIP','STATE','DUPLICATE','SCOPE','BAD_ARTIFACT','MISSING','MANIFEST','DEPENDENCY','DRIFT','BAD_PATH','DB_PATH']
    sys.exit(160+keys.index(msg) if msg in keys else 199)
env['need']=validate
env['deploy']('preflight',pin,raw)
PY
