#!/bin/bash
set -eu
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sqlite3,os,time,sys,pwd,re,json
from pathlib import Path
def require(ok,n):
    if not ok:raise SystemExit(n)
base=Path('/var/lib/xj-owner-transfer-shop-admin-1220')
key=base/'ephemeral.pem'
require(os.geteuid()==0 and base.resolve()==base and base.stat().st_uid==0 and not base.stat().st_mode&0o077,10)
write=False
if write and key.exists():
    require(key.resolve()==key and key.is_file() and not key.stat().st_mode&0o077 and key.stat().st_uid==0,11)
    key.unlink()
require(not key.exists(),11)
account=pwd.getpwnam('xuanjun-customer')
require(account.pw_uid==986,12)
os.setgroups([]);os.setgid(account.pw_gid);os.setuid(account.pw_uid)
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts.pr122_customer_core import Center
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
require(db.resolve()==db and db.is_file() and db.stat().st_uid==account.pw_uid,15)
con=sqlite3.connect(db.as_uri()+'?mode='+('rw' if write else 'ro'),uri=True,timeout=8,isolation_level=None)
c=Center.__new__(Center)
c.db=con;c.clock=time.time;c.activity_ready=True
try:
    con.execute('BEGIN IMMEDIATE' if write else 'BEGIN')
    def setting(k):
        r=con.execute('SELECT v FROM settings WHERE k=?',(k,)).fetchone()
        return json.loads(r[0]) if r else None
    require(con.execute("SELECT v FROM settings WHERE k='maintenance'").fetchone()==('0',),20)
    f=setting('ecosystem_founder_v1')
    require(type(f) is dict and set(f)=={'user_id','active','version'} and type(f['version']) is int and f['version']==1 and f['active'] is True,21)
    uid=f['user_id']
    require(re.fullmatch('u_[a-f0-9]{24}',uid) and con.execute('SELECT count(*) FROM accounts WHERE id=? AND verified=1',(uid,)).fetchone()==(1,),22)
    require(con.execute("SELECT count(*) FROM audit WHERE event='ECOSYSTEM_FOUNDER_BOUND' AND object_id='single-account-v1'").fetchone()==(1,),23)
    expected=dict(version=1,user_id=uid,active=True,permissions=['catalog.price','gifts.manage'])
    if write and setting('shop_manager_v1') is None:
        con.execute("INSERT INTO settings(k,v) VALUES('shop_manager_v1',?)",(json.dumps(expected,separators=(',',':')),))
        c.audit('','owner-approved','SHOP_MANAGER_BOUND','shop-pricing-gifts-v1')
    m=setting('shop_manager_v1')
    require(m==expected and m['active'] is True and type(m['version']) is int,24)
    require(con.execute("SELECT count(*) FROM audit WHERE event='SHOP_MANAGER_BOUND' AND object_id='shop-pricing-gifts-v1'").fetchone()==(1,),25)
    from scripts.shop_management import manager
    require(manager(c,uid),26)
    check=con.execute("SELECT EXISTS(SELECT 1 FROM accounts a JOIN sessions s ON s.user_id=a.id WHERE a.id=? AND a.verified=1 AND a.epoch=s.epoch AND s.expires>?)",(uid,int(time.time()))).fetchone()[0]
    require(check==1,41)
    con.commit()
finally:con.close()
PY
