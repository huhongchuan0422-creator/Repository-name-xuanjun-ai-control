#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='8db578b987467508c0d48d338a783fafa48f40ea16525a7a0c83471a9b31605d'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=43745:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('customer-gifts.py')
if hashlib.sha256(code).hexdigest()!='d32e4610a78ed68ad4603b2a124962d47a33c61c88eec6782e77e16734dc4565':raise SystemExit('TOOL')
ns={}
exec(compile(code,'customer-gifts.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
