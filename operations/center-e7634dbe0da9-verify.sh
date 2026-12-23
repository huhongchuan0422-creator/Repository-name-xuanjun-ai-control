#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='e7634dbe0da96550cdc0402ef1e3bd6e37660e1f985ed8b2b198727133d1c273'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=125044:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='eff3b0b05706777bfe0574fa5bc34616deed841362890fb92fda0a4b244edda2':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('verify',raw,digest)
import subprocess
for suffix,word in [('app.js',b'setupFeedback'),('app.css',b'#xj-feedback')]:
 response=subprocess.check_output(['curl','--max-time','6','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/customer/center/'+suffix])
 if word not in response:raise SystemExit(61)
PY
