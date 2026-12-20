#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='9fc93cc923501a83bcfdd8deac1253d3fcf40caa6e3c12a9091495493400d22d'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=190639:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('workbench.py')
if hashlib.sha256(code).hexdigest()!='fdb3c0829cef34350fcdedbb3c8f09ff2404fb02573d2edc6f093bd683f1e0cc':raise SystemExit('TOOL')
ns={}
exec(compile(code,'workbench.py','exec'),ns)
ns['dispatch']('preflight',raw,digest)
PY
