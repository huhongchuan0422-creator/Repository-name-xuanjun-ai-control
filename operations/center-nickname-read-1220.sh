#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,pwd,hashlib,subprocess,json
root=P('/usr/local/lib/xuanjun-customer-center')
mf=json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
d={}
for row in mf['files']:
 path=root/row['path']
 if path.name in ['pr122_customer_http.py','pr122_customer_core.py','app.js','app.css','index.html'] and (path.parent==root/'scripts' or path.parent==root/'deploy/pr122-customer-center/ui'):
  assert path.resolve()==path
  data=path.read_bytes()
  assert hashlib.sha256(data).hexdigest()==row['sha256']
  d[path.name]=row['sha256']
  if path.name=='pr122_customer_http.py':
   d['trial_time']=b"collab_registered_at" in data
   d['name_present']=b"change_nickname" in data
for unit in ('center.service','delivery.timer','delivery.service'):
 d[unit]=subprocess.check_output(['systemctl','show','-p','ActiveState','--value','xuanjun-customer-'+unit]).decode().strip()
d['headroom']=os.statvfs('/var').f_bavail*os.statvfs('/var').f_frsize>64000000
fd=os.open('/tmp/xj-sh-capacity-namepre1220-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY