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
stamp=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/otp6-transaction.log')
cut=int(next(line.split()[0] for line in stamp.read_text().splitlines() if line.endswith('CHECKED')))
since=max(cut,1797697200)
d['cut']=cut;d['since']=since
d['after_cut']=db.execute("select count(*) from outbox where kind='VERIFY' and at>=?",(cut,)).fetchone()[0]
d['pending_all']=db.execute("select count(*) from outbox where status='PENDING'").fetchone()[0]
d['registrations']=db.execute("select count(*) from audit where event='REGISTER' and at>=?",(since,)).fetchone()[0]
d['verifications']=db.execute("select count(*) from audit where event='EMAIL_VERIFIED' and at>=?",(since,)).fetchone()[0]
d['rate3']=db.execute("select count(*) from rate_limits where window>? and n>=3",(now-900,)).fetchone()[0]

for status in ('PENDING','UNKNOWN','SENT','DELIVERED','FAILED','CANCELLED','SENDING','NOT_SUBMITTED','DEFINITE_REJECTED','INFLIGHT','ACCEPTED'):
 d[status]=db.execute("select count(*) from outbox where kind='VERIFY' and at>=? and status=?",(since,status)).fetchone()[0]
d['since_total'],d['last_seconds']=db.execute("select count(*),?-max(at) from outbox where kind='VERIFY' and at>=?",(now,since)).fetchone()
if db.execute("select 1 from sqlite_master where type='table' and name='mail_provider_attempts'").fetchone():
 d['attempts']={k:db.execute("select count(*) from mail_provider_attempts where created>=? and detail=?",(since,k)).fetchone()[0] for k in ('SUBMIT_STARTED','ACCEPTED_BY_PROVIDER','RATE_LIMITED','AUTH_FAILED','PROVIDER_REJECTED','TRANSPORT_TIMEOUT','TRANSPORT_UNCERTAIN','RECONCILIATION_PENDING','RECONCILED_NOT_SUBMITTED','DELIVERED_RECEIPT')}
db.close()
for f in ['community_mail_delivery.py','pr122_customer_core.py','pr122_customer_ops.py','pr122_customer_http.py']:
 p=r/'scripts'/f
 if p.is_file():
  data=p.read_bytes()
  d[f]=[sha(data),data.count(b'if oid:self.deliver_outbox(oid)'),b'drain_outbox(c)' in data]
d['diskMiB']=os.statvfs('/var').f_bavail*os.statvfs('/var').f_frsize//1048576
d['load']=os.getloadavg()
d['cores']=os.cpu_count()
d['availableMiB']=int(next(x.split()[1] for x in P('/proc/meminfo').read_text().splitlines() if x.startswith('MemAvailable:')))//1024

d['delivery_ok']=subprocess.check_output(['systemctl','show','--property=Result','--value','xuanjun-customer-delivery.service']).strip()==b'success'
fd=os.open('/tmp/xj-sh-capacity-otp6status1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY