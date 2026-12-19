#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
d={'root':r.is_dir() and r.resolve()==r,'lock':P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').is_file()}
for unit in ('center.service','delivery.service','delivery.timer'):
 d[unit]=subprocess.call(['systemctl','is-active','--quiet','xuanjun-customer-'+unit])==0
if d['root']:
 p=r/'CUSTOMER_MANIFEST.json'
 d['manifest']=p.is_file()
 if d['manifest']:
  raw=p.read_bytes()
  d['sha']=sha(raw); m=json.loads(raw); d['count']=len(m['files'])
  d['keys']=sorted(m)[:12];bad=0
  for x in m['files']:
   q=r/x['path']
   if not q.is_file() or q.resolve()!=q or r not in q.parents:bad+=1;continue
   data=q.read_bytes();s=sha(data)
   if s!=x['sha256'] or len(data)!=x['size']:bad+=1
   if q.name=='pr122_customer_core.py' or (q.name in ['index.html','app.css','app.js'] and q.parent.name=='ui') or s in ['f1062f875f162bd7235512b74177d89cf5e00444d63067b7eb7159b6a16b565c','7e009ccb01523b75daba7c43650ffa5f2a5b8c99cd32a4bf06aa52d34a349db6','2c08bbf42abedd7fc7c06843db00cc464209b722bcfec61f1c29038a00942da9']:
    d[x['path']]=[s,len(data)]
  d['drift']=bad
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
f=stage/'masked-transaction.log'
d['phases']=[x.split()[-1] for x in f.read_text().splitlines() if x.split()[-1] in ('BACKED_UP','APPLY','CHECKED','RECOVER','RESTORED')] if f.is_file() else []
d['old']=(stage/'masked-original').is_dir()
d['compat']=(stage/'compatible').is_dir()
d['deliveryInactive']=subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive'
d['staged']=stage.is_dir()
d['lastfail']=subprocess.check_output(['systemctl','show','--property=Result','--value','xuanjun-customer-center.service']).strip()==b'success'
d['http']=sha((r/'scripts/pr122_customer_http.py').read_bytes())
d['previous_ok']=(stage/'home-direct-transaction.log').read_text().split()[-1]=='CHECKED'
if f.is_file():d['last']=[x.split()[-1] for x in f.read_text().splitlines() if x.split()[-1].startswith('PROBE_')][-5:]
fd=os.open('/tmp/xj-sh-capacity-maskcheck-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY