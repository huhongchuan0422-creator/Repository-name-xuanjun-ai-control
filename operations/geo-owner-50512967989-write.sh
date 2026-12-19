#!/bin/bash
set -eu
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import base64,hashlib,json,os,pwd,re,sqlite3,stat,sys,time
from cryptography.hazmat.primitives import hashes,serialization
from cryptography.hazmat.primitives.asymmetric import padding
phase='write'
base=Path('/var/lib/xj-owner-transfer-50512967989')
def require(ok,code):
    if not ok:raise SystemExit(code)
require(os.geteuid()==0 and base.resolve()==base and base.stat().st_uid==0 and not base.stat().st_mode&0o077,10)
key=base/'ephemeral.pem'
require(key.resolve()==key and key.is_file() and not key.stat().st_mode&0o077 and key.stat().st_uid==0,11)
private=serialization.load_pem_private_key(key.read_bytes(),None)
pub=private.public_key().public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo)
require(pub==base64.b64decode('MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAx6OeRv28o8llvdiddDEFXYzT8k2Vjmd8hBc57didFtJAozAHvw1yLIB7xDsqOExF/GQ/Sv8eZgPIz1lS3Jjp38MzcR7CYyB1f+HbqwQd7QSSNKbXb0TCFoVoFxB/DRdVIAOtLY32dFQ3f+cbFqqSr0Pg9f+XJpvwJt2l4lsK+oYOlufgS/XkZRdX5jITUkJe5f6aBgEzOeyySQC9210ZaX/XL/UUjD0puuDcCRaF7RVRhjczhaHVcNQktquYNF2weaY9SnKkhxRVZBGuerk1balk9fnNtqhOfRypthBYpu+8YayCOsJ3kFOJVAmjd0mtqK0Adk3eNxz2qHOJ+B0mVt77I92lIkBqmE4EJoVnJZRgFuMnnmMQ/Kh8k44+OhB6sF0Al+GO+fPdp67SbYvWXDclA+ZKO2L2e8BhCHDUVH5SQVCL63lA3EZk9u3Yqm19NWeVl8K/Ebul5nJ9qtQwlFWruUspjMkaA7YiGyHfih/JOIk+HsUZ/1ihI9hybgezAgMBAAE='),12)
raw=private.decrypt(base64.b64decode('lvntZU3uQRSgcjnANnJgl8B3y9ULcOr/P0wwp/t4Oow1ggUJZEchP1YwHBvLvwZLDDtUpqrtxBIRO3ocxb2QJV4caX8KT5H8k74neVtj3FzjYOGzdGeqKmPnyg1Fvnh75u4uFWtQhe8bJb05PDVGXfiC/rjCypYPaS29EYGwjwxht7nKL9ZbFvoXvcEWeXg1xz0rcxrK9aq8QNynUUSJi+WtrqkUL33rzCU3tWY0i94dWwG8Vp2FMv7FU1SheB9GkaFXiuaVfuDzsQQEw53hEnq3kZP2h+1k4l8jYTv83LE5N7DERnUwLXf/Pq1BaOSA0tgnUsOUd+i/RMIryzDZkcyJWAibXfAg3q7XgUHXVWxYHLGCSSGLGr9DuMgBfDxsS4CmfODyifqL12htP6IGj4swADU17T+mJVvUDGgkpMQxVh22yfIIFBLN6fHOuZIrqIKBPmw4NRL20UGMy7N8a7ttKWQa4k1XmVQYNkj6vPF9J4FNf+CAD0HE1XxRqkpZ'),padding.OAEP(mgf=padding.MGF1(hashes.SHA256()),algorithm=hashes.SHA256(),label=b'geo-owner-50512967989'))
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
from scripts.pr122_customer_http import _account_status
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
setting='ecosystem_founder_v1'
def check_record():
    require(conn.execute("SELECT v FROM settings WHERE k='maintenance'").fetchone()==('0',),20)
    rows=conn.execute('SELECT id,email_enc FROM accounts WHERE verified=1 AND email_idx=?',(c.idx(target),)).fetchall()
    require(len(rows)==1,21)
    uid,blob=rows[0]
    require(re.fullmatch('u_[a-f0-9]{24}',uid) and email(c.decrypt(blob,uid).decode())==target,22)
    expected={'version':1,'user_id':uid,'active':True}
    found=conn.execute('SELECT v FROM settings WHERE k=?',(setting,)).fetchone()
    if found:
        obj=json.loads(found[0])
        require(obj==expected and type(obj['version']) is int and obj['active'] is True,23)
    elif phase=='write':
        conn.execute('INSERT INTO settings(k,v) VALUES(?,?)',(setting,json.dumps(expected,separators=(',',':'))))
        c.audit('','owner-approved','ECOSYSTEM_FOUNDER_BOUND','single-account-v1')
    else:raise SystemExit(24)
    require(_account_status(c,uid,{})=={'ecosystem_founder':True},25)
    require(_account_status(c,'not-an-account',{})=={},26)
    require(conn.execute("SELECT count(*) FROM audit WHERE event='ECOSYSTEM_FOUNDER_BOUND' AND object_id='single-account-v1'").fetchone()[0]==1,27)
try:
    conn.execute('BEGIN IMMEDIATE' if phase=='write' else 'BEGIN')
    check_record()
    conn.commit()
finally:conn.close()
PY
