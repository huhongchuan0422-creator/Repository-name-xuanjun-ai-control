#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib, os, stat, subprocess
pin='4cc8231d2847a2c8b7f771c6cc3c6ed4ad5b32270c8b70ec0ebbd4543334a472'
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('admin-prepare-'+pin+'.sh')
if path.resolve(strict=True)!=path: raise SystemExit(54)
with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
    meta=os.fstat(f.fileno())
    if not stat.S_ISREG(meta.st_mode) or meta.st_nlink!=1 or meta.st_size!=5785 or meta.st_mode&0o077:
        raise SystemExit(54)
    data=f.read(5786)
if hashlib.sha256(data).hexdigest()!=pin:raise SystemExit(55)
result=subprocess.run(['/bin/bash','--noprofile','--norc','-s'],input=data,env={'PATH':'/usr/sbin:/usr/bin:/sbin:/bin','LANG':'C.UTF-8'},stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=35)
if result.returncode:raise SystemExit(result.returncode)
if result.stdout.strip()!=b'CENTER_UPGRADE_PREPARE 0e10acb72b3645fb42a09f07cba4bedacd2630a268f59563b10c06c062a29c16':raise SystemExit(56)
print('CENTER_PREPARED_NO_TRAFFIC_CHANGE')
PY
