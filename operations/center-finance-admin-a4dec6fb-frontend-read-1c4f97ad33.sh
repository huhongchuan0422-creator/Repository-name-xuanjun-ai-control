#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'

import hashlib,io,json,sys,zipfile
from pathlib import Path
PIN='a4dec6fba5b3d58a2a58356d9075f0d61135e95adee7eadf6635a1c70c8b921a'
BASE='8f2d33b0ddec71ed4d6bba98b3477a94b27e8003be5e04cf18179dfdeceee562'
def sha(raw):return hashlib.sha256(raw).hexdigest()
def read(path):
    if path.resolve()!=path or not path.is_file() or path.stat().st_mode&2:
        sys.exit(160)
    return path.read_bytes()
root=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')
slot=state/('admin-'+PIN)
prior=state/('admin-'+BASE)
if (slot/'pending').exists() or (prior/'pending').exists():
    sys.exit(161)
archive=read(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+PIN+'.zip'))
if sha(archive)!=PIN:sys.exit(162)
with zipfile.ZipFile(io.BytesIO(archive)) as z:
    manifest=json.loads(z.read('manifest.json'))['files']
    parts={k:z.read(k) for k in ('frontend.py','frontend.json')}
    if any(manifest[name]!={'size':len(data),'sha256':sha(data)} for name,data in parts.items()):
        sys.exit(163)
    ns={}
    exec(compile(parts['frontend.py'],'sealed_frontend','exec'),ns)
files={}
baseline=json.loads(read(prior/'plan'))
if baseline['pin']!=BASE:sys.exit(164)
for i,n in enumerate(('app.js','app.css','index.html')):
    name='deploy/pr122-customer-center/ui/management/'+n
    files[n]=read(root/name)
    if sha(files[n])!=baseline['after'][name]:sys.exit(165+i)
if sha(files['app.js'])!=ns['LOCATOR_BEFORE'][1]:
    print('UI_PROJECTION_HASH_MISMATCH',sha(files['app.js']),ns['LOCATOR_BEFORE'][1])
    sys.exit(168)
try:
    ns['_locator_parent'](files,json.loads(parts['frontend.json']))
except Exception as err:
    desc=str(err)
    codes={'WEB_SCOPE':169,'Unknown delivery locator input':170,'Delivery locator anchor drift':171}
    print('UI_PARENT_ERROR_CLASS',type(err).__name__)
    if desc in ('app.js','app.css','index.html'):sys.exit(172+('app.js','app.css','index.html').index(desc))
    sys.exit(codes.get(desc,175))
try:
    result=ns['apply_upgrade'](files,json.loads(parts['frontend.json']))
except ValueError as err:
    sys.exit({'Unknown delivery locator input':170,'Delivery locator anchor drift':171,
              'Unexpected delivery locator projection':176}.get(str(err),177))
if sha(result['app.js'])!=ns['LOCATOR_AFTER']:sys.exit(178)
print('DELIVERY_FRONTEND_PROBE_OK')

PY
