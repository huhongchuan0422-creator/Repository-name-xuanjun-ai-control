#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='ceab36cbf30fc7629b4a46b5de8a8ce14d889cf661e41ac219e34840878956dd'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=93422:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('public-market.py')
if hashlib.sha256(code).hexdigest()!='7838ba17364bcf6f77e8053ef435ad8374205c234630918ff4d9f5b3d93b0474':raise SystemExit('TOOL')
ns={}
exec(compile(code,'public-market.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
