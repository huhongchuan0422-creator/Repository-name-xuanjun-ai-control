#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import sqlite3
p=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert p.resolve()==p and p.is_file()
c=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=4)
c.execute('pragma query_only=ON')
c.execute('begin')
def n(q):return c.execute(q).fetchone()[0]
import hashlib
d={}
q="""select count(*) from accounts a where verified=1 and exists(select 1 from audit v join audit r on r.actor=v.actor and r.seq<v.seq where v.event='EMAIL_VERIFIED' and r.event='REGISTER' and v.actor=v.object_id and r.actor=r.object_id and v.actor=a.id and v.project='' and r.project='' and v.at>=1797091200 and r.at>=1797091200)"""
d['verifiedSince1213']=n(q)
d['verified']=n('select count(*) from accounts where verified=1')
d['distinctVerified']=n('select count(distinct email_idx) from accounts where verified=1')
d['priorVerifications']=n("select count(*) from audit where event='EMAIL_VERIFIED' and at<1797091200")
d['web23Legacy']=n("select count(*) from sqlite_master where type='table' and (name like '%voucher%' or name like '%coupon%' or name like '%wallet%' or name like '%benefit%' or name like '%ecv%')")
d['grantSchema']=[t[0] for t in c.execute("select name from sqlite_master where type='table' and name like '%grant%'") if t[0].replace('_','').isalpha() and len(t[0])<=40]
d['manifest']=hashlib.sha256(P('/usr/local/lib/xuanjun-customer-center/CUSTOMER_MANIFEST.json').read_bytes()).hexdigest()
d['auditChain']=True
parent='0'*64
for row in c.execute('select project,actor,event,object_id,at,parent,sha from audit order by seq'):
 if row[5]!=parent or hashlib.sha256(json.dumps(row[:6],separators=(',',':'),ensure_ascii=False,sort_keys=True).encode()).hexdigest()!=row[6]:d['auditChain']=False
 parent=row[6]
c.close()
fd=os.open('/tmp/xj-sh-capacity-grantproof-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY