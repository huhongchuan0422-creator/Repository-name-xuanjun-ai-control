#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,stat,subprocess
from pathlib import Path
f=Path('/var/lib/xuanjun-saas-catalog/public/catalog.json')
route='/api/public/saas/catalog/v1'
a=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,check=True).stdout
info={'mapped':route.encode() in a,'present':f.is_file(),'safe':False}
if f.is_file() and f.resolve()==f and f.stat().st_size<=524288 and not f.stat().st_mode&2:
    raw=f.read_bytes()
    info['sha256']=hashlib.sha256(raw).hexdigest()
    try:
        d=json.loads(raw);rows=d['items']
        assert set(d)=={'items','revision','generatedAt','schemaVersion'} and d['schemaVersion']==1 and type(d['revision'])==int and d['revision']>=0
        assert type(rows)==list and len(rows)<=500
        for i in rows:
            assert set(i)=={'key','sku','provider','billingMode','prices','depends','listed','checkoutEnabled','checkoutPath'}
            assert i['listed']==True
        info.update({'safe':True,'count':len(rows),'revision':d['revision']})
    except Exception:pass
path='/tmp/pr122-locale21-19f19ea31f0f-source.jsonl'
fd=os.open(path,os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as o:o.write(json.dumps({'stage':'checked','state':'catalog_source','status':info})+'\n')
PY
