#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='dbb2233d4a14e60a93afa246b7fe7fa4a480ddd904cce8ed5e2ea3d223c21ca1'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=35124:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='6241a9a8d6061146b5261fd224eb55cbea5554c76724eebddc625cb707ef435c':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
