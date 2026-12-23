#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='e31c73b7bb0e4b2c3ad8355a34868a6fd3d768724a7ca819e523264507090588'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=128136:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='3b7c5dec65bb07fc02d7024428b18a5a2ed6cb112c688105965ace5841698b7f':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
