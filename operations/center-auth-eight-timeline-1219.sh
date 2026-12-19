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
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
lines=(stage/'auth-transaction.log').read_text().splitlines()
t=int(lines[0].split()[0])
d['timing']=[int(x.split()[0])-t for x in lines]
u='xuanjun-customer-center.service'
raw=subprocess.check_output(['journalctl','--no-pager','--since','@'+str(t-1),'--until','@'+str(t+65),'-u',u,'-o','json'])
tags=['Stopping','Stopped','Starting','Started','failed','timeout','SOURCE_DRIFT','HOLD','Traceback','Error','Deactivated','exit-code','Terminated','Killed']
d['events']=[]
for x in raw.splitlines():
 z=json.loads(x);ms=str(z.get('MESSAGE',''))
 hit=[a for a in tags if a.lower() in ms.lower()]
 if hit:d['events'].append([int(z['__REALTIME_TIMESTAMP'])//1000000-t,hit])
d['events']=d['events'][:22]
d['backupMatches']=all((stage/'original'/p.name).read_bytes()==p.read_bytes() for p in [r/'CUSTOMER_MANIFEST.json',r/'scripts/pr122_customer_core.py']+[r/'deploy/pr122-customer-center/ui'/x for x in ('index.html','app.css','app.js')])
fd=os.open('/tmp/xj-sh-capacity-auth8e-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY