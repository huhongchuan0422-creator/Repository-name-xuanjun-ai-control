#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='a53abdae9504c4270d3a9f53c826769bdfe1754088637c68edee775271298eb0'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=13878:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('admin-step.py')
if hashlib.sha256(code).hexdigest()!='9a379df80ecc911a07d479453074b61b487ce9fd2640e5ed578fdbc564852a8c':raise SystemExit('TOOL')
ns={}
exec(compile(code,'admin-step.py','exec'),ns)
ns['dispatch']('verify',raw,digest)
import subprocess
for suffix,word in [('app.js',b'setupFeedback'),('app.css',b'#xj-feedback')]:
 response=subprocess.check_output(['curl','--max-time','6','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/customer/center/'+suffix])
 if word not in response:raise SystemExit(61)
PY
