#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,stat,subprocess
from pathlib import Path
sha='93f15549f8db7eb67572438bb9794454d767e7628d730b742146e07c79c220b7'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+sha+'.sh')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=14363:raise SystemExit(81)
data=p.read_bytes()
if hashlib.sha256(data).hexdigest()!=sha:raise SystemExit(82)
result=subprocess.run(['/bin/bash','-seu'],input=data,env={'PATH':'/usr/bin:/bin','HOME':'/tmp'},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=105)
raise SystemExit(result.returncode)
PY
