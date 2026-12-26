#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,io,sys,traceback,zipfile,fcntl
from pathlib import Path
def report(t,e,tb):
    line=traceback.extract_tb(tb)[-1].lineno
    print('GEO_REFRESH_CHECK',line,t.__name__)
    sys.exit(30+line%190)
sys.excepthook=report
pin='10a5fac7b3d95ddf34421f0aaadc0786506ca0e843ce9ffdfbd34fcc97f01d49'
mode='activate'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert p.resolve()==p and p.is_file() and not p.stat().st_mode&2
data=p.read_bytes()
assert hashlib.sha256(data).hexdigest()==pin
lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
with zipfile.ZipFile(io.BytesIO(data)) as z:
    assert z.namelist()==['deploy.py','geo-workspace.zip']
    static=z.read('geo-workspace.zip')
    assert hashlib.sha256(static).hexdigest()=='466787ed5efaed6850df230b8b2c90c4a3572499f6e38711a1a5a3e85e428f29'
    mod={'static_package':static}
    exec(compile(z.read('deploy.py'),'geo-rollout','exec'),mod)
    mod['run_action'](mode)
PY
