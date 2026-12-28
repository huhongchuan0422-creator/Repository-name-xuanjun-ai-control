#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,pathlib
root=pathlib.Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
files={
 'scripts/enterprise_services.py':'f858e74f98675361f73ba9dd2cfc7810c1d41475f5a944b00f0ea373fcc28d53',
 'scripts/xj_prepaid.py':'ccee089cda48941090d04cc0a199508ffcda6ea7434b0f4a711036a92e7c3f68',
}
if manifest.resolve()!=manifest or not manifest.is_file():
    raise SystemExit(149)
baseline=manifest.read_bytes()
rows=json.loads(baseline)['files']
missing=0
for i,(name,expected) in enumerate(files.items()):
    p=root/name
    if p.resolve()!=p or not p.is_file():
        raise SystemExit(149)
    data=p.read_bytes()
    digest=hashlib.sha256(data).hexdigest()
    matches=[row for row in rows if row['path']==name]
    if len(matches)!=1 or (matches[0]['sha256'],matches[0]['size'])!=(digest,len(data)):
        raise SystemExit(149)
    if digest!=expected:
        missing|=1<<i
if manifest.read_bytes()!=baseline:
    raise SystemExit(149)
raise SystemExit(140+missing)
PY
