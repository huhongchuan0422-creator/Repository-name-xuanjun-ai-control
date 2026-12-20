#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='546d6e0c5f95c39c464b05c5e95fcc97855b4ac8c3b4beb061513ec6772d8d66'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=202830:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('workbench.py')
if hashlib.sha256(code).hexdigest()!='6e3f465a49b3ee3219fb5e374325c3e0dff905c12bc665fef3bfb30ae25dbbb7':raise SystemExit('TOOL')
ns={}
exec(compile(code,'workbench.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
