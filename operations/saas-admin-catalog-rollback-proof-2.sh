#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
from json import loads
root=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219/saas-admin-catalog-2')
key='deploy/pr122-customer-center/ui/management/app.js'
def rows(path):
    return {r['path']:r for r in loads(path.read_bytes())['files']}
def digest(data):
    return sha256(data).hexdigest()
current=rows(root/'CUSTOMER_MANIFEST.json')
old=rows(state/'manifest.json')
assert digest((state/'app.js').read_bytes())==old[key]['sha256']
assert digest((root/key).read_bytes())==current[key]['sha256']==loads((state/'active.json').read_bytes())[key]
for name in ('app.css','index.html'):
    rel='deploy/pr122-customer-center/ui/management/'+name
    assert digest((root/rel).read_bytes())==current[rel]['sha256']==old[rel]['sha256']
PY
