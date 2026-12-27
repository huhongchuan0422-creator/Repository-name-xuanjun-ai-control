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
mask=0
for name,h in expected.items():
    path=app/name
    if path.resolve()!=path:raise SystemExit(121)
    found=sha(path.read_bytes()) if path.is_file() else None
    if found!=manifest.get(name):raise SystemExit(122)
    if found!=h:
        mask|={'enterprise_inference.py':1,'enterprise_models.py':2,'enterprise_transport.py':4,
               'quota_pool.py':8,'pr122_customer_http.py':16}.get(path.name,32 if name.startswith('deploy/') else 64)
raise SystemExit(mask)
PY
