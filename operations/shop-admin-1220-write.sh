#!/bin/bash
set -eu
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import base64,hashlib,json,os,pwd,re,sqlite3,stat,sys,time
from cryptography.hazmat.primitives import hashes,serialization
from cryptography.hazmat.primitives.asymmetric import padding
phase='write'
base=Path('/var/lib/xj-owner-transfer-shop-admin-1220')
def require(ok,code):
    if not ok:raise SystemExit(code)
require(os.geteuid()==0 and base.resolve()==base and base.stat().st_uid==0 and not base.stat().st_mode&0o077,10)
key=base/'ephemeral.pem'
require(key.resolve()==key and key.is_file() and not key.stat().st_mode&0o077 and key.stat().st_uid==0,11)
private=serialization.load_pem_private_key(key.read_bytes(),None)
pub=private.public_key().public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo)
require(pub==base64.b64decode('MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAxTLRNuJIkfgScfBLicazPjGkYDEHtih9MQxBNzc7XUmFraro8SGpZKVXWSagWUHXuUCt/oAGpe7jSMGhbR2cbmH6jsMZkMlNnFL/KjqA8UwWhEyg31+rSKRTtJ1gBUHll8Jc/WEaHAOpuYWJ6wSHSOsEVTcLL5zWNCc0f4Mx3nBsiosfuvFNk7IsMzmPSiStGwPjkG2cL5BXCoWUAbEo8SvDSsTV6ODrdASC1UN8iE83BwZ7ztKYr3wiSzj6wxKvCgJRl/0OJTiZVDAyhfy0Dw/lD6dRFKt9qnIzyOuI7wrafaqij5yhMyEkn3Gw1/qA3aaGIhX47japMbRJFWg9GT/w99AplRuqzscYSgPA8S4jwyUk+pfJbG1xH+8XbWrxcp+CL/RqKOw9lgNF1Zo+fKwbjL+1R5+JgJdKJotifgGAdq267wxWH245c+uHEMzLqB9XQ9HxTyQ07eV7VjFk5EcOzSIfp+g3PQHIvqgoQ12zEbcopP7aK8L6ccljZqKxAgMBAAE='),12)
raw=private.decrypt(base64.b64decode('FkBi7s7VrUMn4wR89xs9HNpMXAjjoQskLAblmBeGrD7aMbN6DrV2ilRW38zuT2pHZb/7aNN/Xtjyhz9WCut8XiQmwmr+5y0tvlZChxnVTr6WW4IsJkFW9tZvaEGjb7va3w9tNykZOdADr+aPsAY1PUC3eegNp6Z4rhwzAbbMV3qdzwFaev6aK/36LFGb2VbpxrN4eq/oD1L9W2SIssxNsvoWFRM7kbvOuCl081Uw+vWz4iOnmdp0rRWdhCN8LJ6c/Srs5JZkn/8Ltj5m5Z+jyt62mNJ5Z/Gdct9alNRxG1LJ6qXt14mu0VnrnrAYAy3JR+D7l4EODoqY8DBbKIdh31VvCn0espmbr2QHT3VbGgf2Q3oMGDD416SLD+uhTbpkmT0RWWlD0XT/50E5Mf1SlMRdi57aDQVndI6ga19eu2Xs/vy+AUit72zu9ND0SEbH+BjuGlD2DyHuBN1KOt0B3g+OenPxPeHug3l6cbIKyj1npOUYtq19MrYRhRthv+RH'),padding.OAEP(mgf=padding.MGF1(hashes.SHA256()),algorithm=hashes.SHA256(),label=b'shop-admin-1220'))
del private
config=Path('/etc/xuanjun-customer-center/config.json')
require(config.resolve()==config and config.stat().st_uid==0 and not config.stat().st_mode&0o077,13)
cfg=json.loads(config.read_bytes())
keys={k:base64.b64decode(v,validate=True) for k,v in cfg['keys'].items()}
del cfg
account=pwd.getpwnam('xuanjun-customer')
require(account.pw_uid>0,14)
os.setgroups([]);os.setgid(account.pw_gid);os.setuid(account.pw_uid)
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts.pr122_customer_core import Center,email
target=email(raw.decode())
del raw
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
require(db.resolve()==db and db.is_file() and db.stat().st_uid==account.pw_uid,15)
conn=sqlite3.connect(db.as_uri()+'?mode='+('rw' if phase=='write' else 'ro'),uri=True,timeout=8,isolation_level=None)
conn.execute('PRAGMA foreign_keys=ON')
# Use only the existing Center lookup, decryption and audit methods. Do not run schema installers.
c=Center.__new__(Center)
c.db=conn;c.keys=keys;c.clock=time.time;c.activity_ready=True
c.index_key=conn.execute("SELECT v FROM settings WHERE k='index_key'").fetchone()[0]
setting='shop_manager_v1'
def check_record():
    require(conn.execute("SELECT v FROM settings WHERE k='maintenance'").fetchone()==('0',),20)
    rows=conn.execute('SELECT id,email_enc FROM accounts WHERE verified=1 AND email_idx=?',(c.idx(target),)).fetchall()
    require(len(rows)==1,21)
    uid,blob=rows[0]
    require(re.fullmatch('u_[a-f0-9]{24}',uid) and email(c.decrypt(blob,uid).decode())==target,22)
    expected={'version':1,'user_id':uid,'active':True,'permissions':['catalog.price','gifts.manage']}
    found=conn.execute('SELECT v FROM settings WHERE k=?',(setting,)).fetchone()
    if found:
        obj=json.loads(found[0])
        require(obj==expected and type(obj['version']) is int and obj['active'] is True,23)
    elif phase=='write':
        conn.execute('INSERT INTO settings(k,v) VALUES(?,?)',(setting,json.dumps(expected,separators=(',',':'))))
        c.audit('','owner-approved','SHOP_MANAGER_BOUND','shop-pricing-gifts-v1')
    else:raise SystemExit(24)
    require(conn.execute("SELECT count(*) FROM audit WHERE event='SHOP_MANAGER_BOUND' AND object_id='shop-pricing-gifts-v1'").fetchone()[0]==1,27)
try:
    conn.execute('BEGIN IMMEDIATE' if phase=='write' else 'BEGIN')
    check_record()
    conn.commit()
finally:conn.close()
PY
