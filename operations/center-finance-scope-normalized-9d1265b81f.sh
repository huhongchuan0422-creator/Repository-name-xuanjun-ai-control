#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import json,hashlib,zipfile,io
pin='32fd657762869dac1adc772e4c26c15552cee35ef9c9eb45f0429c3bf5e8fcdf'
app=Path('/usr/local/lib/xuanjun-customer-center')
raw=(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')).read_bytes()
sha=lambda data:hashlib.sha256(data).hexdigest()
if sha(raw)!=pin:raise SystemExit(120)
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    expected=json.loads(z.read('backend.json'))['before']
    expected.update({'deploy/pr122-customer-center/ui/management/'+k:h for k,h in json.loads(z.read('frontend.json'))['before'].items()})
expected['scripts/enterprise_transport.py']='71e71f29dff16c69253c32c5cbb225ad8c2cb2f0db54217c139e7b3f909cddd0'
expected['scripts/enterprise_inference.py']='6d54518f90ae8674c81be367640216249ddb65c5e1b8d9a2adb304b495756dd9'
manifest={r['path']:r['sha256'] for r in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
accepted={'scripts/admin_step.py': ['060a522c21cd5ab6d45c35d315733851ad940403ca2761d0076021bef2953fda'], 'scripts/enterprise_chats.py': ['c7933260abe23234aed1cb3c960e29ac38880f1e049f278916e81f445ebc1a46'], 'scripts/enterprise_inference.py': ['9e47e950b5bd4f3cb8db079ba1623e37bed515b802f0db6ac29dac57ced2235e', '065ecc6023ef223145d8571c5745ce324e69b2e74655875ef4c0bd556318dae0'], 'scripts/enterprise_models.py': ['f9f9a0664807f1a56d80474d0fbfbfbeb2cf4a5621db469851b029e5dce5b0b3'], 'scripts/finance_inputs.py': ['27c65fae133fba3abd962651406ad843c3e4047519f9147796468b4532257a88'], 'scripts/pr122_customer_http.py': ['f34c5234b35a75cfdb5d23af3ca52e143ce30787efd5d88b7656027ff204af06'], 'scripts/quota_pool.py': ['a8490bfbfb55982b7bb6bd9b8dfb879aca526d76d71877ae33f6a9c07f6f1396'], 'scripts/user_directory.py': ['1d57f095852745f78c4cc1068c2a82679950998d588a7184271d1cfd340a5310'], 'scripts/enterprise_transport.py': ['f909a9d5ad46382d1e412b8f5901e28fbc6ae6f87ecbf862b9b2236b7ecd3614'], 'deploy/pr122-customer-center/ui/management/app.js': ['87aa5eaa20b989cb19ab31ae5eb5e5f7c8244fe7f24a799ea096d97901d39aad'], 'deploy/pr122-customer-center/ui/management/app.css': ['3880b573953c73418fbbf23019c195031a21fada5eeb4a6fa50d16841d3ac9df'], 'deploy/pr122-customer-center/ui/management/index.html': ['31722b66e51cac8475005b81a2ca39e464d289a5956aecdec826b74e9df94e26']}
mask=0
for name,h in expected.items():
    path=app/name
    if path.resolve()!=path:raise SystemExit(121)
    found=sha(path.read_bytes()) if path.is_file() else None
    if found!=manifest.get(name):raise SystemExit(122)
    if found!=h and not (found and name in accepted and
            sha(path.read_bytes().decode('utf-8-sig').replace('\r\n','\n').encode()) in accepted[name]):
        mask|={'enterprise_inference.py':1,'enterprise_models.py':2,'enterprise_transport.py':4,
               'quota_pool.py':8,'pr122_customer_http.py':16}.get(path.name,32 if name.startswith('deploy/') else 64)
raise SystemExit(mask)
PY
