#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,hashlib,json,zipfile,fcntl
pin='8574eb1c15fc07637e31f6972ebbccdbd0a2025308d272e6bcf337ee7762a1a2'
z=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
sha=lambda b:hashlib.sha256(b).hexdigest()
assert z.resolve()==z and sha(z.read_bytes())==pin
with zipfile.ZipFile(z) as f:spec=json.loads(f.read('patch.json'))
fd=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(fd,fcntl.LOCK_SH|fcntl.LOCK_NB)
root=Path('/usr/local/lib/xuanjun-customer-center')
rows={r['path']:r for r in json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
keys=['817664e7328a3b8deba6978b7c84694fcc139a8405b42f545d6c3b8c893cd7e1','0d8e32669b9f2b641b55eb205f02a9da8fc8b1171325ebfdaa307dffb70661fc','0390c44ff2f352c3c040b0241e07ed61f919526244306178328254f41d115cfc','7c58c80aa616bc93d3759b80a57c960c2f307bf5c887e6a76131400c17bae926','3119659dd6d0cd9cd15ae0f59e680722b2e1cc24b6667a676d08af939f8933e6','4551ce403e7d0f13a415eadab662c14cf7d745267cb8c9306567e7d795ec1d04','27b3289f10dc81fd34324d6fb6290c398095b58f049aefab6d4d3cc819e6c924','6b0a2853fee0d5c57ed667334a6749a16294ad5df39447faad23683284663cf1']
geo=http=0
for i,(name,pin0) in enumerate(sorted({**spec['before'],**spec['unchanged'],'deploy/pr122-customer-center/ui/app.css':'2505c98c85f9d3fe27688b098431b5db82ec3eb4d8bb0790bbeb33da38763dbe'}.items())):
    p=root/name
    if p.resolve()!=p or name not in rows or not p.is_file():sys.exit(60+i)
    actual=sha(p.read_bytes())
    if actual!=rows[name]['sha256']:sys.exit(100+i)
    if name=='scripts/pr122_customer_geo.py':
        geo=keys.index(actual) if actual in keys else 9
    elif name=='scripts/pr122_customer_http.py':
        http=0 if actual==pin0 else 1 if actual=='54c2a121457c7d67596c6d30959e4b421f85ad4f8883226c195353096e5d616f' else 2
    elif actual!=pin0:sys.exit(120+i)
if 'scripts/geo_paid_access.py' in rows:sys.exit(150)
sys.exit(0 if geo==http==0 else 160+geo+10*http)
PY
