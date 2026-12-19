#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path as P
import os,sys,pwd,json,time,sqlite3,hashlib,contextlib,fcntl
import traceback
fd=os.open('/tmp/xj-sh-capacity-grantdiag-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
try:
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
 src=sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=5,isolation_level=None)
 c=sqlite3.connect(':memory:',isolation_level=None)
 src.backup(c);src.close()
 c.execute('PRAGMA foreign_keys=ON')
 c.execute('BEGIN IMMEDIATE')
 class Tx:
  db=c
  @staticmethod
  def now():return int(time.time())
  @contextlib.contextmanager
  def tx(self):
   assert c.in_transaction
   yield
 def n(q):return c.execute(q).fetchone()[0]
 def check():
  assert n('select count(*) from web23_voucher')==3
  assert n('select count(*) from web23_voucher_owner')==3
  assert n('select count(*) from web23_grant_event')==0
  for uid, in c.execute('select id from accounts where verified=1'):
   summary=cr.b.summary(c,cr.Source(cr._config(c)),uid)
   coupon=summary['coupon']
   assert coupon['remainingFen']==100000 and coupon['remainingUses']==5 and coupon['usable'] is True
   assert 90*86400-90<coupon['expires']-time.time()<=90*86400
   assert summary['registrationECV'] is None
 try:
  assert n('select count(*) from accounts where verified=1')==3
  assert n('select count(distinct email_idx) from accounts where verified=1')==3
  assert not n("select count(*) from settings where k='web23_registration_v1'")
  assert not n("select count(*) from sqlite_master where type='table' and (name like 'web23_%' or name like '%coupon%' or name like '%voucher%')")
  anchor='0'*64
  for row in c.execute('select project,actor,event,object_id,at,parent,sha from audit order by seq'):
   assert row[5]==anchor and hashlib.sha256(json.dumps(row[:6],separators=(',',':'),ensure_ascii=False,sort_keys=True).encode()).hexdigest()==row[6]
   anchor=row[6]
  seq,sha=c.execute('select seq,sha from audit order by seq desc limit 1').fetchone()
  rows=list(cr._evidence(c,0))
  assert len(rows)==3 and n("select count(*) from audit where event='EMAIL_VERIFIED'")==3
  history={}
  for row in rows:
   _,uid,at,digest,reg=cr._audit(row)
   assert 1797091200<=at<=int(time.time()) and c.execute("select at from audit where seq=?",(reg,)).fetchone()[0]>=1797091200
   history[uid]=dict(verificationSha=digest,state='eligible',voucherUnissued=True)
  rule=dict(verified=True,rule='WEB-23',environment='production',tenant='xuanjunai.xin',campaign='WEB-23-20261213',starts=1797091200,enabled=True,identitySource='accounts.id',singleTenantVerified=True,rosterVerified=True,cutoverSeq=seq,cutoverSha=sha,newVerifiedEligible=True,voucherHistoryVerified=True,globalOrderVerified=False,history=history)
  c.execute('insert into settings(k,v) values(?,?)',(cr.NAME,json.dumps(rule,separators=(',',':'))))
  center=Tx()
  cr.sync(center,batch=32)
  check()
  cr.sync(center,batch=32)
  check()
  c.rollback()
 except BaseException:
  c.rollback()
  raise
 finally:c.close()
 d={'plan':True}
except Exception as err:
 d={'plan':False,'kind':type(err).__name__,'line':[f.lineno for f in traceback.extract_tb(err.__traceback__)],'sqlite':getattr(err,'sqlite_errorname',None)}
os.write(fd,json.dumps(d).encode());os.close(fd)
PY
