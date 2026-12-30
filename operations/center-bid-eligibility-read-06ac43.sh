#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,stat,subprocess
from pathlib import Path
sha='06ac430e3b1b19ce74e4419aee0ba29170c6f05b8d4efe2a2ba9e3c6247f01ba'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+sha+'.sh')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=1601:raise SystemExit(81)
data=p.read_bytes()
if hashlib.sha256(data).hexdigest()!=sha:raise SystemExit(82)
result=subprocess.run(['/bin/bash','-seu'],input=data,env={'PATH':'/usr/bin:/bin','HOME':'/tmp'},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=105)
raise SystemExit(result.returncode)
PY
