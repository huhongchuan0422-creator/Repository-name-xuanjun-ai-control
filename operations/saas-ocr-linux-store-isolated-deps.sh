#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,tempfile,zipfile,subprocess,sys,os,pwd
from pathlib import Path
from importlib.util import find_spec
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-cc6b1ce03ae440437754a6cd36feab7958c78287c7ee3285d6ce44922530430c.zip')
assert hashlib.sha256(p.read_bytes()).hexdigest()=='cc6b1ce03ae440437754a6cd36feab7958c78287c7ee3285d6ce44922530430c'
names={'services/ocr_engine/'+n for n in ('secure_store.py','test_secure_store.py','ocr_core.py','test_ocr_core.py')}
with tempfile.TemporaryDirectory(dir='/var/tmp',prefix='saas-ocr-test-') as tmp,zipfile.ZipFile(p) as z:
    assert set(z.namelist())==names
    z.extractall(tmp)
    account=pwd.getpwnam('xuanjun-customer')
    deps=Path(tmp)/'deps'
    fetch=subprocess.run([sys.executable,'-m','pip','--disable-pip-version-check','install','--only-binary=:all:','--retries','1','--timeout','10','--target',str(deps),'cryptography==46.0.3'],capture_output=True,timeout=35)
    if fetch.returncode:raise SystemExit(133)
    os.chown(tmp,account.pw_uid,account.pw_gid)
    for name in names:
        q=Path(tmp)/name
        os.chown(q,account.pw_uid,account.pw_gid)
    result=subprocess.run(['/usr/sbin/runuser','-u',account.pw_name,'--','/usr/bin/python3','-B','-m','unittest',
       'services.ocr_engine.test_ocr_core','services.ocr_engine.test_secure_store'],cwd=tmp,capture_output=True,timeout=30,env={'PATH':'/usr/bin:/bin','PYTHONPATH':str(deps),'LANG':'C.UTF-8'})
    if result.returncode or b'Ran 23 tests' not in result.stderr: raise SystemExit(132)
PY
