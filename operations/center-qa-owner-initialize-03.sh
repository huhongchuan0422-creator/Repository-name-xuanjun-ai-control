#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
systemd-run --quiet --wait --pipe --collect --uid=xuanjun-customer --property=UMask=0077 --property=PrivateNetwork=yes --property=NoNewPrivileges=yes --property=ProtectSystem=strict --property=ReadWritePaths=/var/lib/xuanjun-customer-center --property=LoadCredential=runtime.json:/etc/xuanjun-customer-center/runtime.json /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sys,os,json,secrets,hashlib,sqlite3
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
def sha(v):return hashlib.sha256(v.encode()).hexdigest()
def need(ok,n):
 if not ok:raise SystemExit(n)
def run():
 need(hashlib.sha256((app/'scripts/enterprise_accounts.py').read_bytes()).hexdigest()=='d5723444ad2389b47e5db71e93d8e260e2fce049379c7e27d40d5c6c3a43ed97',31)
 sys.path.insert(0,str(app))
 from scripts import pr122_customer_ops as ops,enterprise_accounts as accounts
 config=json.loads((Path(os.environ['CREDENTIALS_DIRECTORY'])/'runtime.json').read_bytes())
 ops.validate_runtime_contexts(config,config)
 need(ops.runtime_profile(config)==ops.GEO_TRIAL,32)
 c=ops.factory(config,defer_delivery=True)
 db=c.db
 db.create_function('qa_subject',1,sha)
 def allow(action,tab,col,*args):
  if action==sqlite3.SQLITE_INSERT and tab not in ('audit','enterprise_orgs','enterprise_members','enterprise_account_links'):return sqlite3.SQLITE_DENY
  if action==sqlite3.SQLITE_UPDATE and (tab,col)!=('enterprise_members','initial'):return sqlite3.SQLITE_DENY
  if action==sqlite3.SQLITE_DELETE:return sqlite3.SQLITE_DENY
  return sqlite3.SQLITE_OK

 name='玄钧客户端联调测试企业 01'
 with c.tx():
  rows=db.execute('SELECT id,email_enc FROM accounts WHERE verified=1 AND qa_subject(id)=?',('fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba',)).fetchall()
  need(len(rows)==1,33)
  uid,enc=rows[0]
  address=c.decrypt(enc,uid).decode()
  need(address.endswith('+xjclientqa01@gmail.com'),34)
  need(not accounts.authorized(c,uid),35)
  accounts.install(db)
  need(db.in_transaction,40)
  db.set_authorizer(allow)
  def check():
   return db.execute("""SELECT o.name,m.role,m.enabled,m.initial,l.account FROM enterprise_members m JOIN enterprise_orgs o ON o.id=m.org LEFT JOIN enterprise_account_links l ON l.member=m.id WHERE m.login=? OR l.account=? OR o.name=?""",(address,uid,name)).fetchall()
  if not check():
   need(not db.execute('SELECT 1 FROM enterprise_orgs WHERE name=?',(name,)).fetchone(),36)
   org=secrets.token_hex(16)
   db.execute('INSERT INTO enterprise_orgs(id,name,seats,created_at) VALUES(?,?,?,?)',(org,name,1,c.now()))
   accounts.add_member(c,org,'admin',address,address,None)
   c.audit('',uid,'QA_ENTERPRISE_CREATED_BY_OPERATIONS',org)
  need([tuple(row) for row in check()]==[(name,'admin',1,0,uid)],37)
 db.close()
 print('QA_ORG_BOUND')
try:run()
except Exception as e:
 import traceback
 print(type(e).__name__,[(Path(f.filename).name,f.lineno) for f in traceback.extract_tb(e.__traceback__)[-4:]])
 line=next((f.lineno for f in traceback.extract_tb(e.__traceback__) if f.name=='run'),0)
 if 'no such table' in str(e):sys.exit(100+line)
 if 'not authorized' in str(e):sys.exit(150+line)
 sys.exit(50+line)
PY