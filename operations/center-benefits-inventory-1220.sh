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
d={'scope':'center_only','verified':n('select count(*) from accounts where verified=1'),'events':n("select count(*) from audit where event='EMAIL_VERIFIED'"),'matched':n("select count(*) from accounts a where a.verified=1 and (select count(*) from audit where event='EMAIL_VERIFIED' and actor=a.id and object_id=a.id)=1 and exists(select 1 from audit where event='REGISTER' and actor=a.id and object_id=a.id)"),'policy':n("select count(*) from settings where k='web23_registration_v1'"),'founder':n("select count(*) from settings where k='ecosystem_founder_v1'")}
tabs={r[0] for r in c.execute("select name from sqlite_master where type='table'")}
for name in ('web23_registration','web23_grant_event','web23_coupon','wallet','benefits'):
 d[name]=n('select count(*) from '+name) if name in tabs else None
for k in ['ecv','reward','benefit','grant','coupon','voucher','wallet','referral','web23','credit']:
 d[k+'_sources']=[sum(k in t.lower() for t in tabs),c.execute("select count(*) from settings where lower(k) like ?",('%'+k+'%',)).fetchone()[0],c.execute("select count(*) from audit where lower(event) like ?",('%'+k+'%',)).fetchone()[0]]
d['desktop_db']=P('/var/lib/xuanjun-desktop/workspace.sqlite').is_file()
c.close()
fd=os.open('/tmp/xj-sh-capacity-grantcheck-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY