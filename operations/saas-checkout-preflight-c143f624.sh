#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import io,hashlib,zipfile,sys,traceback
pin='c143f6241b134084f4f59125294c02b532fffcefef4a3921092b57ea26cd5f68'
job='preflight'
def report(t,e,tb):
    line=traceback.extract_tb(tb)[-1].lineno
    print('CHECKOUT_CONTROL',job,t.__name__,line)
    sys.exit(20+line if 0<line<205 else 227)
sys.excepthook=report
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert path.resolve()==path and path.is_file()
raw=path.read_bytes()
assert hashlib.sha256(raw).hexdigest()==pin
with zipfile.ZipFile(io.BytesIO(raw)) as archive:
    assert len(archive.namelist())==19 and len(set(archive.namelist()))==19
    src=archive.read('deploy.py')
    assert hashlib.sha256(src).hexdigest()=='d7d9055d268e155bf8c3cc60e714d767ba618f33a7981c6179d2676435111d85'
    ctx={'__name__':'checkout_release'}
    exec(compile(src,'deploy.py','exec'),ctx)
    ctx['run'](archive,pin,job)
print('CHECKOUT_VERIFIED',job,pin)
PY
