#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import json,stat
pin='ed9b9af9f32bea05e06e44a8704b22458cb79f4b21426d7f90a9c1960f1883c0'
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('u1-registered-'+pin)
if not state.exists():raise SystemExit(82)
if state.resolve()!=state or not stat.S_ISREG(state.lstat().st_mode) or state.stat().st_size>4096:raise SystemExit(83)
src,old,dst,new=json.loads(state.read_bytes())
if Path(src).parent!=Path(dst).parent or not Path(dst).name.endswith(pin[:24]):raise SystemExit(84)
for folder,digest in [(src,old),(dst,new)]:
 p=Path(folder)/'owner-service.zip'
 if p.resolve()!=p or not stat.S_ISREG(p.lstat().st_mode) or sha256(p.read_bytes()).hexdigest()!=digest:raise SystemExit(85)
PY
