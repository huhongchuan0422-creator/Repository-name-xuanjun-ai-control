#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,stat,subprocess
from pathlib import Path
sha='3ef5c4287f62d61e7a5f424778121c21ce9ca8abac05797086d9c1b87a693657'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+sha+'.sh')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=11487:raise SystemExit(81)
data=p.read_bytes()
if hashlib.sha256(data).hexdigest()!=sha:raise SystemExit(82)
result=subprocess.run(['/bin/bash','-seu'],input=data,env={'PATH':'/usr/bin:/bin','HOME':'/tmp'},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=105)
raise SystemExit(result.returncode)
PY
