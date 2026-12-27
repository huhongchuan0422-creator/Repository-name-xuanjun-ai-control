#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import json,io,zipfile
pin='32fd657762869dac1adc772e4c26c15552cee35ef9c9eb45f0429c3bf5e8fcdf'
app=Path('/usr/local/lib/xuanjun-customer-center')
blob=(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')).read_bytes()
if sha256(blob).hexdigest()!=pin:raise SystemExit(125)
with zipfile.ZipFile(io.BytesIO(blob)) as z:
    expected=json.loads(z.read('backend.json'))['before']
    expected.update({'deploy/pr122-customer-center/ui/management/'+k:h for k,h in json.loads(z.read('frontend.json'))['before'].items()})
manifest={r['path']:r['sha256'] for r in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
flags=0
for path,h in expected.items():
    if h is None:
        if path in manifest:flags|=128
        continue
    if h==manifest.get(path):continue
    flags|={'admin_step.py':1,'enterprise_chats.py':2,'finance_inputs.py':4,'user_directory.py':8,
            'app.js':16,'app.css':32,'index.html':64}.get(Path(path).name,0)
raise SystemExit(flags)
PY
