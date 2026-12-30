#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib, os, stat, subprocess
pin='5f740ff37eacaa8a6111ac066b2e316e76cf446ae22f15ba49102559d56cb1a9'
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('admin-activate-'+pin+'.sh')
if path.resolve(strict=True)!=path: raise SystemExit(54)
with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
    meta=os.fstat(f.fileno())
    if not stat.S_ISREG(meta.st_mode) or meta.st_nlink!=1 or meta.st_size!=5790 or meta.st_mode&0o077:
        raise SystemExit(54)
    data=f.read(5791)
if hashlib.sha256(data).hexdigest()!=pin:raise SystemExit(55)
result=subprocess.run(['/bin/bash','--noprofile','--norc','-s'],input=data,env={'PATH':'/usr/sbin:/usr/bin:/sbin:/bin','LANG':'C.UTF-8'},stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=35)
if result.returncode:raise SystemExit(result.returncode)
if result.stdout.strip()!=b'CENTER_UPGRADE_ACTIVATE 26b78a8176b43efa927d82e25136e493188b226465b4a7dec7f3c53ad6efc341':raise SystemExit(56)
print('CENTER_ACTIVATE_OK')
PY
