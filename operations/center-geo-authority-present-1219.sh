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
import sqlite3
p=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert p.is_file() and p.resolve()==p
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=3)
db.execute('pragma query_only=1')
db.execute('begin')
for k,q in {
'has_revision':"select 1 from settings where k='authority_revision' and cast(v as integer)>0",
'has_sync':"select 1 from audit where event='AUTHORITY_SYNC'",
'has_project':"select 1 from projects",
'has_owner':"select 1 from projects p join members m on p.id=m.project and p.owner=m.user_id where p.active=1 and m.active=1 and m.role='OWNER' and length(p.authority_ref)>0",
'geo_schema':"select 1 from sqlite_master where type='table' and name like '%geo%'"
}.items():
 try:d[k]=bool(db.execute(q+' limit 1').fetchone())
 except sqlite3.Error:d[k]=None
db.close()
fd=os.open('/tmp/xj-sh-capacity-geoauth1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY