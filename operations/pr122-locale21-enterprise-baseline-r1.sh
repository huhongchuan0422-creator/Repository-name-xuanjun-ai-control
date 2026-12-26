#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,json,os
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
rows={r['path']:r for r in manifest['files']}
paths=['scripts/'+n+'.py' for n in ('pr122_customer_http','pr122_customer_profile','pr122_customer_core','workspace','enterprise_accounts','enterprise_services')]
paths.append('deploy/pr122-customer-center/ui/app.js')
items=[]
for p in paths:
    f=root/p
    if not f.is_file() or f.resolve()!=f:
        items.append(dict(path=p,present=False))
        continue
    body=f.read_bytes()
    sha=hashlib.sha256(body).hexdigest()
    items.append(dict(path=p,sha=sha,manifest=rows.get(p,{}).get('sha256')==sha,constructor=body.count(b'server=CustomerUnixServer(str(path),App(') if p.endswith('pr122_customer_http.py') else None))
out=Path('/tmp/pr122-locale21-enterprise-baseline-r1.jsonl')
with out.open('x') as f:f.write(json.dumps(dict(stage='checked',items=items))+'\n')
os.chmod(out,0o644)
PY
