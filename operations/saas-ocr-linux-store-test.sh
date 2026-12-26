#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,tempfile,zipfile,subprocess,sys,os,pwd
from pathlib import Path
from importlib.util import find_spec
if find_spec('cryptography') is None:raise SystemExit(131)
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-cc6b1ce03ae440437754a6cd36feab7958c78287c7ee3285d6ce44922530430c.zip')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='cc6b1ce03ae440437754a6cd36feab7958c78287c7ee3285d6ce44922530430c'
names={'services/ocr_engine/'+n for n in ('secure_store.py','test_secure_store.py','ocr_core.py','test_ocr_core.py')}
with tempfile.TemporaryDirectory(dir='/var/tmp',prefix='saas-ocr-test-') as tmp,zipfile.ZipFile(p) as z:
    assert set(z.namelist())==names
    z.extractall(tmp)
    account=pwd.getpwnam('xuanjun-customer')
    os.chown(tmp,account.pw_uid,account.pw_gid)
    for name in names:
        q=Path(tmp)/name
        os.chown(q,account.pw_uid,account.pw_gid)
    result=subprocess.run(['/usr/sbin/runuser','-u',account.pw_name,'--','/usr/bin/python3','-B','-m','unittest',
       'services.ocr_engine.test_ocr_core','services.ocr_engine.test_secure_store'],cwd=tmp,capture_output=True,timeout=30)
    if result.returncode or b'Ran 23 tests' not in result.stderr: raise SystemExit(132)
PY
