#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='2093b250be71f5ddd80bd693acec9767a5c5b1e1e192779a6afe71045171f38e'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=60593:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='4afcacf0585863cd42758248507f8a1e0068e7a31abbba493ef7213bf38112b2':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
