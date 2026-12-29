#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from subprocess import run,PIPE,DEVNULL
import os,stat,time
stamp='dcbd1e9de2d3a2070f51403737b483cff0612f4ec8bf8bb84576839121260be9'
item=Path('/run/xj-probe-'+stamp)
unit='xj-probe-'+stamp[:20]+'.service'
until=time.monotonic()+20
while not item.exists():
    result=run(['/usr/bin/systemctl','is-active',unit],stdout=PIPE,stderr=DEVNULL,timeout=4)
    if result.stdout.strip() not in (b'active',b'activating'):
        raise SystemExit(81)
    if time.monotonic()>until:
        raise SystemExit(80)
    time.sleep(2)
with os.fdopen(os.open(item,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as source:
    info=os.fstat(source.fileno())
    if info.st_uid or info.st_mode&0o077 or not stat.S_ISREG(info.st_mode):
        raise SystemExit(82)
    outcome=source.read(5)
if not outcome.isdigit() or int(outcome)>199:
    raise SystemExit(83)
raise SystemExit(int(outcome))
PY
