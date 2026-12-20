#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='3fcc3bac26af120252ac4b194d397196a007e8cf0c69ffca992c291c92a37db6'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=83908:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('public-market.py')
if hashlib.sha256(code).hexdigest()!='7d2094e698c4a3642d976dca2f118c1ce4c15a2e5b72c028614bb30d98334620':raise SystemExit('TOOL')
ns={}
exec(compile(code,'public-market.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
