#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
systemd-run --quiet --wait --pipe --collect --uid=xuanjun-customer --property=UMask=0077 --property=PrivateNetwork=yes --property=NoNewPrivileges=yes --property=ProtectSystem=strict --property=ReadWritePaths=/var/lib/xuanjun-customer-center --property=LoadCredential=runtime.json:/etc/xuanjun-customer-center/runtime.json /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sys,json,os,sqlite3,hashlib
from pathlib import Path
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts import pr122_customer_ops as ops
cfg=json.loads((Path(os.environ['CREDENTIALS_DIRECTORY'])/'runtime.json').read_bytes())
c=ops.factory(cfg,defer_delivery=True)
db=c.db
import secrets,stat
vault=Path('/var/lib/xuanjun-customer-center/qa-credentials')
vault.mkdir(mode=0o700,exist_ok=True)
assert vault.resolve()==vault and vault.stat().st_uid==os.getuid() and vault.stat().st_mode&0o077==0
def check(ok,n):
 if not ok:raise SystemExit(n)
def cred(ref):
 p=vault/(ref+'.json')
 check(p.resolve()==p and not p.is_symlink(),40)
 if not p.exists():
  obj=dict(reference=ref,id='u_'+secrets.token_hex(12),email=ref+'@qa.xuanjunai.xin',password=secrets.token_urlsafe(36)+'!7Qa')
  with p.open('x') as out:
   os.fchmod(out.fileno(),0o600);json.dump(obj,out);out.flush();os.fsync(out.fileno())
 check(p.stat().st_uid==os.getuid() and p.stat().st_mode&0o077==0 and p.stat().st_nlink==1,41)
 x=json.loads(p.read_bytes())
 check(x['email']==ref+'@qa.xuanjunai.xin' and x['reference']==ref,42)
 return x
items=[cred('center-unified-qa'+i) for i in ('01','02')]
check(items[0]['id']!=items[1]['id'] and items[0]['password']!=items[1]['password'],43)
with c.tx():
 for x in items:
  uid,address=x['id'],x['email']
  row=db.execute('SELECT id,verified FROM accounts WHERE email_idx=?',(c.idx(address),)).fetchone()
  if row:
   check(row[0]==uid and row[1]==1,44)
   continue
  salt=secrets.token_bytes(16)
  value=c.password(x['password'],salt)
  db.execute('INSERT INTO accounts(id,email_idx,email_enc,salt,password,verified) VALUES(?,?,?,?,?,1)',(uid,c.idx(address),c.encrypt(address.encode(),uid),salt,value))
  c.audit('',uid,'INTERNAL_QA_PROVISIONED',uid)
for i,x in enumerate(items):
 try:
  session=c.login(x['email'],x['password'])
  check(session['user_id']==x['id'],45+i)
  c.logout(session['token'])
 except Exception:raise SystemExit(50+i)
PY