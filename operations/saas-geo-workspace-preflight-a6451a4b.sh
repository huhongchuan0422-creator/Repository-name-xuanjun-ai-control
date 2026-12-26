#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,hashlib,io,traceback,zipfile
pin='a6451a4bc00fdb7888daa60297abe828e92ab4813639da12cdb06f89160194a6'
job='preflight'
def report(t,e,tb):
    line=traceback.extract_tb(tb)[-1].lineno
    print('SAAS_PAID_GEO_FAILED',line,t.__name__)
    sys.exit(30+line%190)
sys.excepthook=report
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert p.resolve()==p and p.is_file() and not p.stat().st_mode&2
raw=p.read_bytes()
assert hashlib.sha256(raw).hexdigest()==pin
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    mod={}
    exec(compile(z.read('deploy.py'),'scope-deploy','exec'),mod)
    mod['deploy'](job,pin,raw)
print('SAAS_PAID_GEO_OK',job,pin)
PY
