#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='29ea56ee01eb9dd883525e7b5b54b90a0b2a45af132b490400ae6c6611067766'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=190682:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('workbench.py')
if hashlib.sha256(code).hexdigest()!='3b84969246f5dff808975c995a7181fdd4f2b73b430b35298da1389b89d7e613':raise SystemExit('TOOL')
ns={}
exec(compile(code,'workbench.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
