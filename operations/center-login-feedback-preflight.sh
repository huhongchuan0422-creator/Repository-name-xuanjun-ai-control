#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='820f5ff92425ff7fdf391468c7808b2a5f5fb0f17fff0ebed7facd34c174b6e7'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=39746:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('login-feedback.py')
if hashlib.sha256(code).hexdigest()!='c47f3a9bdf2134c0fe365417c5f9aef91033f493acc589bc25778d1c77d4f88e':raise SystemExit('TOOL')
ns={}
exec(compile(code,'login-feedback.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
