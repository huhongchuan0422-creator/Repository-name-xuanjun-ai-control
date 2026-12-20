#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='d42ca05f0f8f0d6924c262ffd494fd1250fb2d3e5e5432a2b7ef3c1ee4c81b60'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=38222:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('landing.py')
if hashlib.sha256(code).hexdigest()!='d75c56cedc18270129740b8bca5ac875796c5991edb61749a76386af376c48e4':raise SystemExit('TOOL')
ns={}
exec(compile(code,'landing.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
