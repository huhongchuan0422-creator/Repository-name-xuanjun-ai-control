#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='8731502978f2dcb3aef586d2b5099ab06a8d48164782c5e9cec880ca8dd008c5'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=24720:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='d08de4738c215e368e23855c0e4cea97ba3b05f269e311cb37a9e15589bad33f':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
