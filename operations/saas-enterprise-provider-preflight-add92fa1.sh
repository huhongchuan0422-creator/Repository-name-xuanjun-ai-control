#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,hashlib,io,traceback,zipfile
pin='add92fa185d0f9f412e775c994a19bcb9eea6d2428a69b4c2c8003f6db11ff1d'
job='preflight'
def report(t,e,tb):
    line=traceback.extract_tb(tb)[-1].lineno
    import re
    code=str(e) if type(e) is RuntimeError and re.fullmatch('[A-Za-z0-9_]{1,80}',str(e)) else t.__name__
    print('SAAS_ENTERPRISE_PROVIDER_FAILED',line,code)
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
print('SAAS_ENTERPRISE_PROVIDER_OK',job,pin)
PY
