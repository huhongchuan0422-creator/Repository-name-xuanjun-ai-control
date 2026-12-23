#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='2720e9e7284857a97215643f9f37282f15c10165d43358c95cb6b1b94f75fb1e'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=21194:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='1b5a26769f844a8c303592dca10d0084fa2426199e1b339efdff7d1016d4ef4f':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('verify',raw,digest)
import subprocess
for suffix,word in [('app.js',b'setupFeedback'),('app.css',b'#xj-feedback')]:
 response=subprocess.check_output(['curl','--max-time','6','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/customer/center/'+suffix])
 if word not in response:raise SystemExit(61)
PY
