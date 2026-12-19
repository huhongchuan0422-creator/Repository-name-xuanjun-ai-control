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
import sqlite3,time
p=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert p.is_file() and p.resolve()==p
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=3)
db.execute('pragma query_only=1')
db.execute('begin')
now=int(time.time())
d['sample']=now
for status in ('PENDING','UNKNOWN','SENT','DELIVERED','FAILED','CANCELLED','SENDING'):
 d[status]=db.execute("select count(*) from outbox where kind='VERIFY' and at>=? and status=?",(now-3600,status)).fetchone()[0]
d['total_1h'],d['last_seconds']=db.execute("select count(*),?-max(at) from outbox where kind='VERIFY' and at>=?",(now,now-3600)).fetchone()
db.close()
d['delivery_ok']=subprocess.check_output(['systemctl','show','--property=Result','--value','xuanjun-customer-delivery.service']).strip()==b'success'
for n in ('api/me',''):
 try:
  res=subprocess.check_output(['curl','-s','--noproxy','*','--max-time','12','--resolve','xuanjunai.xin:443:127.0.0.1','-o','/dev/null','-w','%{http_code} %{time_total}','https://xuanjunai.xin/customer/center/'+n])
  d['probe_'+n]=res.decode()
 except subprocess.CalledProcessError as e:d['probe_'+n]=e.returncode
fd=os.open('/tmp/xj-sh-capacity-mailstat1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY