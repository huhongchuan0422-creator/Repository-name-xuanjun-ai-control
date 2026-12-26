#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import io,hashlib,zipfile,sys,traceback
pin='cc9eab9422370f4b4d394c0f681f9c07b858c660c8d97891381857c2895634a9'
job='preflight'
def report(t,e,tb):
    if str(e).startswith('VERIFY_') and str(e)[7:].isdigit():sys.exit(int(str(e)[7:]))
    stack=traceback.extract_tb(tb)
    line=stack[-2 if stack[-1].name=='fail' else -1].lineno
    print('CHECKOUT_CONTROL',job,t.__name__,line)
    sys.exit(20+line if 0<line<205 else 227)
sys.excepthook=report
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert path.resolve()==path and path.is_file()
raw=path.read_bytes()
assert hashlib.sha256(raw).hexdigest()==pin
with zipfile.ZipFile(io.BytesIO(raw)) as archive:
    assert len(archive.namelist())==24 and len(set(archive.namelist()))==24
    src=archive.read('deploy.py')
    assert hashlib.sha256(src).hexdigest()=='9627fd8253a76b244984d1c3549a61ed85397b4683923d735bd49ee073101a67'
    ctx={'__name__':'checkout_release'}
    exec(compile(src,'deploy.py','exec'),ctx)
    ctx['run'](archive,pin,job)
print('CHECKOUT_VERIFIED',job,pin)
PY
