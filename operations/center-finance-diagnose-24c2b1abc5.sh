#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,json,subprocess,sys
app=Path('/usr/local/lib/xuanjun-customer-center')
scope=app/'deploy/pr122-customer-center'
md=json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())
files={x['path']:x for x in md['files']}
names=['scripts/area_service.py','ui/management/app.js','ui/management/index.html']
for name in names:
    key='deploy/pr122-customer-center/'+name
    if key not in files:sys.exit(41+names.index(name))
    item=files[key]
    if not (scope/name).is_file():sys.exit(51+names.index(name))
    raw=(scope/name).read_bytes()
    digest=hashlib.sha256(raw).hexdigest()
    if digest!=item['sha256'] or len(raw)!=item['size']:sys.exit(61+names.index(name))
    if name.endswith('app.js') and b'area_read' not in raw:sys.exit(72)
    flags={'area_read':b'area_read' in raw, 'finance_summary':b'finance_summary' in raw}
    print('CENTER_FINANCE_PREIMAGE',name,digest,len(raw),json.dumps(flags))
script=scope/'scripts/finance_summary.py'
print('CENTER_FINANCE_MODULE_EXISTS',script.exists())
subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-customer-center.service'],check=True,timeout=15)
print('CENTER_FINANCE_READONLY_PREFLIGHT_OK')
PY
