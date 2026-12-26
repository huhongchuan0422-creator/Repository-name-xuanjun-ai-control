#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import json,stat,os
from pathlib import Path
p=Path('/tmp/pr122-locale21-f2559e692245-plan3.jsonl')
if not p.exists():raise SystemExit(220)
fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW)
info=os.fstat(fd)
assert stat.S_ISREG(info.st_mode) and info.st_uid==0 and info.st_size<2048
r=json.loads(os.read(fd,2048))
if r.get('state')!='passed':
    line=r['status'][1]
    raise SystemExit(40+line if type(line)==int and 0<line<175 else 219)
PY
