#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import sys,hashlib,io,zipfile,traceback
from pathlib import Path
pin='f35ae8a44ec73a5ebc35f8b14b3507cca9bcfb5d7239232f04b296c020d00e58'
job='preflight'
def report(t,e,tb):
 frame=traceback.extract_tb(tb)[-1]
 print('COMMUNITY_MERCHANT_FAILURE',job,frame.lineno,t.__name__)
 sys.exit(20+frame.lineno%200)
sys.excepthook=report
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and src.is_file() and not src.stat().st_mode&2
raw=src.read_bytes()
assert hashlib.sha256(raw).hexdigest()==pin
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 assert sorted(z.namelist())==['catalog.py','deploy.py','release.json']
 env={}
 exec(compile(z.read('deploy.py'),'deploy.py','exec'),env)
 env['main'](raw,pin,job)
print('COMMUNITY_MERCHANT_OK',job,pin)
PY
