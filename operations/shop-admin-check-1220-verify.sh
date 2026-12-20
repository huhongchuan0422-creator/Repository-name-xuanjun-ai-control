#!/bin/bash
set -eu
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import base64,hashlib,json,os,pwd,re,sqlite3,stat,sys,time
from cryptography.hazmat.primitives import hashes,serialization
from cryptography.hazmat.primitives.asymmetric import padding
phase='read'
base=Path('/var/lib/xj-owner-transfer-shop-admin-check-1220')
def require(ok,code):
    if not ok:raise SystemExit(code)
require(os.geteuid()==0 and base.resolve()==base and base.stat().st_uid==0 and not base.stat().st_mode&0o077,10)
key=base/'ephemeral.pem'
require(key.resolve()==key and key.is_file() and not key.stat().st_mode&0o077 and key.stat().st_uid==0,11)
private=serialization.load_pem_private_key(key.read_bytes(),None)
pub=private.public_key().public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo)
require(pub==base64.b64decode('MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAsEdSCI427aIbykdXpIdqf4rQs1205Pxhwjd3ZgbP/QB9dW/4aWypmlidF1PF73ylgBu+yN7p4+uj1ptZGg1MDUjBZ38U+ojoOZ2jolI9mLTtJ+T0C/ii1czbmebqfLYPgOkh9xUsfbpqkTF4vRNF0hs9eI44jPRnCcO5L9UQl7IJ17+6TcO87nvfiAJ/rHd7Oj0G/x+RoHMBPKcjBqAzeS9SmXIGAtW2HSFbPwtgaFK9pzAXw9sl/HhYDS+APTZNN237hP1hTmo2IHUZPKch9N4gt5Btyf/Jy4DX89I2KDR82JxQ4QqylGqKk3TfmmkFiGRhbF2FDrjsRD7++Fe2YQDLgL70uaks7plZY9bv/pnoBVo3D6RgHR/9zZ2OVqGMWdVLBKU5cLIhuZ9hymu5ubpsiXT7wRt/hnaX2pvgCUPgddFti6J6tYxkH5FmUhW1gcEH9YQ7bcBvzMPsNOkDorZtLci0q5AIXHZX2OTswMnV0jFVb+0ZwxZPiBHtC9K9AgMBAAE='),12)
raw=private.decrypt(base64.b64decode('SQpzyWA6CDkOpghbfTspqBhQI+Bt/7H1LhVIzCHbEqK5oJSEsNrzPK97XpXK1KLfmN5jZD9i9oI+A1fwq4CISmYchAM7tDbZXzLNGifdcbi3GfPFW4gwZ2fvQFcVr8KkAI7WlGIOndlYYllrztIHviGnzdbnjxqL2q5lDm6ahugrzYBhJn1WLl1DN6w7sdkrbDpseIb6LkvpbGXQ7wjmyuSAsfaEZl3kUKVXd9GTmEooz0szxJAuhvRCl1dewri4NAsNkKC0flG8lPU+XWdqwX5BdZUTNsuomlYUk9BdOAO4hnmMHRYdHCVTEAmOlDrX8F+XAiRVjzGSZoRqODB8wGXbM/pFVJCYdlF46OGIjDLIvgeAWMpWqPIy+N0bmuOaCJRegspdgFXCLDOtrqOIQ88sgJ2neklfCRAVvZlQsyVSmC8Nyd0TyKrc6LILF7ZhKNgbr/DDHJGQCMrup4kUP3DP8yr1UEKO/IiQLLq8Jv6lD8aplbVZh30T505AY0lI'),padding.OAEP(mgf=padding.MGF1(hashes.SHA256()),algorithm=hashes.SHA256(),label=b'shop-admin-check-1220'))
del private
config=Path('/etc/xuanjun-customer-center/config.json')
require(config.resolve()==config and config.stat().st_uid==0 and not config.stat().st_mode&0o077,13)
cfg=json.loads(config.read_bytes())
keys={k:base64.b64decode(v,validate=True) for k,v in cfg['keys'].items()}
del cfg
account=pwd.getpwnam('xuanjun-customer')
require(account.pw_uid>0,14)
pid=os.fork()
if pid:
    result=os.waitpid(pid,0)[1]
    exitcode=os.waitstatus_to_exitcode(result) if result else 0
    (base/'complete').write_bytes(b'VERIFIED')
    key.unlink()
    raise SystemExit(exitcode if exitcode in (0,32,33,34,35,36,37,38,39) else 31)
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
conn.execute('PRAGMA query_only=ON')
conn.execute('BEGIN')
row=conn.execute('SELECT v FROM settings WHERE k=?',(setting,)).fetchone()
require(row,32)
data=json.loads(row[0])
require(set(data)=={'user_id','version','active'} and data['active'] is True and type(data['version']) is int and data['version']==1,33)
uid=data['user_id']
verified=conn.execute('SELECT email_idx,email_enc FROM accounts WHERE id=? AND verified=1',(uid,)).fetchone()
require(verified and verified[0]==c.idx(target) and email(c.decrypt(verified[1],uid).decode())==target,34)
require(_account_status(c,uid,{'account_status':'VERIFIED'})=={'account_status':'VERIFIED','ecosystem_founder':True},35)
require(_account_status(c,'not-an-account',{})=={},36)
require(conn.execute("SELECT count(*) FROM audit WHERE event='ECOSYSTEM_FOUNDER_BOUND' AND object_id='single-account-v1'").fetchone()[0]==1,37)
from scripts.shop_management import manager
require(manager(c,uid) and not manager(c,'not-an-account'),38)
require(conn.execute("SELECT count(*) FROM audit WHERE event='SHOP_MANAGER_BOUND' AND object_id='shop-pricing-gifts-v1'").fetchone()==(1,),39)
conn.close()
os._exit(0)
PY
