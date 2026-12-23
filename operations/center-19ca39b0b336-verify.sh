#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='19ca39b0b336e3ebe7540d12fb100661b44a14ab4eca4f470ae265b7ab89cced'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=73619:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='dafc8c4fd919262c62bc8cded3d5a7ff61a2e990175ce49445e1d0b356708347':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('verify',raw,digest)
import subprocess
for suffix,word in [('app.js',b'setupFeedback'),('app.css',b'#xj-feedback')]:
 response=subprocess.check_output(['curl','--max-time','6','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/customer/center/'+suffix])
 if word not in response:raise SystemExit(61)
PY
