#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,hashlib,io,traceback,zipfile
pin='199f3b42f2a5c20e6aaaef05ce4d9cde4db33746ff616ad3ab4cd2ce1d8c1818'
def report(t,e,tb):
    while e.__context__ is not None: e=e.__context__
    trace=traceback.extract_tb(e.__traceback__)
    n=trace[-1].lineno
    if len(trace)>1 and n==13:n=trace[-2].lineno
    print('WEBSITE_ICON_FAILED',n,t.__name__)
    sys.exit(30+n%190)
sys.excepthook=report
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert p.resolve()==p and p.is_file() and not p.stat().st_mode&2
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=pin:sys.exit(231)
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    mod={}
    exec(compile(z.read('deploy.py'),'scope-deploy','exec'),mod)
    mod['deploy']('activate',pin,raw)
print('WEBSITE_ICON_OK','activate',pin)
PY
