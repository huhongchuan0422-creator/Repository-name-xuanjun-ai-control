#!/bin/bash
set -euo pipefail
umask 077
exec 9>/run/xj-v5-saas-install.lock
flock -n 9
/usr/bin/python3 -IB - <<'PY'
import sys,hashlib,io,zipfile,traceback
from pathlib import Path
def stop(t,e,tb):
    line=traceback.extract_tb(tb)[-1].lineno
    print('VIDEO_ORIGIN_FAILED',line,t.__name__)
    sys.exit(20+line%200)
sys.excepthook=stop
pin='529bacfb4789a2c0a13528331e66cb6c7e647b45bf0ec9167d7c91950b4a4ff8'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert p.resolve()==p and p.is_file() and not p.stat().st_mode&2
raw=p.read_bytes()
assert hashlib.sha256(raw).hexdigest()==pin
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    mod={}
    exec(compile(z.read('deploy.py'),'video-origin','exec'),mod)
    mod['deploy']('preflight',raw)
print('VIDEO_ORIGIN_OK','preflight',pin)
PY
