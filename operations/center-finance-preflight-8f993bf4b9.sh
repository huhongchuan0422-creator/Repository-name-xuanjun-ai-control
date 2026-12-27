#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,json,subprocess
app=Path('/usr/local/lib/xuanjun-customer-center')
scope=app/'deploy/pr122-customer-center'
md=json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())
files={x['path']:x for x in md['files']}
names=['scripts/area_service.py','ui/management/app.js','ui/management/index.html']
for name in names:
    item=files['deploy/pr122-customer-center/'+name]
    raw=(scope/name).read_bytes()
    digest=hashlib.sha256(raw).hexdigest()
    assert digest==item['sha256'] and len(raw)==item['size']
    flags={'area_read':b'area_read' in raw, 'finance_summary':b'finance_summary' in raw}
    print('CENTER_FINANCE_PREIMAGE',name,digest,len(raw),json.dumps(flags))
script=scope/'scripts/finance_summary.py'
print('CENTER_FINANCE_MODULE_EXISTS',script.exists())
subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-customer-center.service'],check=True,timeout=15)
print('CENTER_FINANCE_READONLY_PREFLIGHT_OK')
PY
