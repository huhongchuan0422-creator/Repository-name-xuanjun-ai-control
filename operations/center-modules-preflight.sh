#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='fb5076855fb8cfe779347ea424e7a2286b59cda22ef842cf7564cc69066f0d22'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=25688:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('modules.py')
if hashlib.sha256(code).hexdigest()!='da0627e1c7345c1ff6d47837ae9913c02f8547a3095c337a06704c7bceb567ec':raise SystemExit('TOOL')
ns={}
exec(compile(code,'modules.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
