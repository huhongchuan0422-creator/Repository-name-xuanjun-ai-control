#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path as P
import os,sys,pwd,json,time,sqlite3,hashlib,contextlib,fcntl
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert (stage/'web23-transaction.log').read_text().split()[-1]=='CHECKED'
root=P('/usr/local/lib/xuanjun-customer-center')
assert root.resolve()==root
for r in json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())['files']:
 p=root/r['path']
 assert p.resolve()==p and root in p.parents and hashlib.sha256(p.read_bytes()).hexdigest()==r['sha256']
account=pwd.getpwnam('xuanjun-customer')
os.setgroups([]);os.setgid(account.pw_gid);os.setuid(account.pw_uid)
sys.path.insert(0,str(root))
from scripts import center_registration as cr
db=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert db.resolve()==db and db.is_file() and db.stat().st_uid==account.pw_uid
c=sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=5,isolation_level=None)
c.execute('PRAGMA query_only=ON')
class Tx:
 db=c
users=list(c.execute("select id from accounts where verified=1"))
assert len(users)>=3
assert c.execute("select count(*) from web23_voucher").fetchone()[0]==len(users)
for uid, in users:
 b=cr.read(Tx(),uid)
 assert b['coupon']['remainingFen']==100000 and b['coupon']['remainingUses']==5 and b['coupon']['usable'] is True
 assert b['registrationECV'] is None
assert c.execute("select count(*) from web23_voucher v join web23_voucher_owner o on v.account=o.account join audit a on v.event='EMAIL_VERIFIED:'||a.sha and a.actor=v.account where v.expires=o.at+7776000 and o.user=v.account").fetchone()[0]==len(users)
c.close()
PY
