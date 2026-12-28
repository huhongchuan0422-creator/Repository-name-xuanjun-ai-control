#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,json
from pathlib import Path
APP=Path('/usr/local/lib/xuanjun-customer-center')
LOCK=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock')
STATE=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')
PARENT='c6d35dfdbcf126177d732c8af0f7e33542213224f68f9340f40280e646d6fffd'
BEFORE='d645671a3911108e2c779da01eabb8caee8ab0cc1ff90217ef316c1511db58a4'
AFTER='7b8276c42b7006ab26a22ab36ebe452f7ffebd5a4a49ee40148268245dceb128'
MAN='CUSTOMER_MANIFEST.json'
FILE='scripts/community_mail_delivery.py'
PINS=('scripts/admin_step.py','scripts/pr122_customer_http.py','deploy/pr122-customer-center/ui/management/app.js')
OLD="            name={'price':'调整定价','visibility':'调整商品展示','grant':'赠送权益','revoke':'撤销赠送','bind-authenticator':'绑定谷歌验证器'}[payload['admin_action']]"
NEW="""            operation = payload.get('admin_action')
            labels = {
                'price': '调整定价',
                'visibility': '调整商品展示',
                'grant': '赠送权益',
                'revoke': '撤销赠送',
                'bind-authenticator': '绑定谷歌验证器',
                'pool_account': '变更模型接入账号',
                'pool_rules': '变更模型调度规则',
            }
            name = labels.get(operation, '后台操作') if isinstance(operation, str) else '后台操作'"""
def need(ok,code):
    if not ok:raise SystemExit(code)
def sha(data):
    return hashlib.sha256(data).hexdigest()
def read(path):
    need(path.resolve()==path and path.is_file() and not path.stat().st_mode&0o022,51)
    return path.read_bytes()
def change(raw,mode):
    old,new=OLD.encode(),NEW.encode()
    if mode=='rollback':old,new=new,old
    need(raw.count(old)==1 and not raw.count(new),52)
    changed=raw.replace(old,new,1)
    compile(changed,FILE,'exec')
    return changed
need(LOCK.resolve()==LOCK and LOCK.is_file(),160)
with LOCK.open('rb') as lock:
 fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
 state=STATE/('admin-'+PARENT)
 need(not (state/'pending').exists(),161)
 plan=json.loads(read(state/'plan'))
 need(plan['pin']==PARENT,162)
 rows=json.loads(read(APP/MAN))['files']
 need(len({r['path'] for r in rows})==len(rows),163)
 byname={r['path']:r for r in rows}
 for name in (*PINS,FILE):
  data=read(APP/name)
  need(byname[name]['sha256']==sha(data) and byname[name]['size']==len(data),164)
  if name!=FILE:need(plan['after'][name]==sha(data),165)
 source=read(APP/FILE)
 result=change(source,'activate')
 need(change(result,'rollback')==source,167)
 import os,pwd
 receipt=Path('/var/tmp/xj-admin-source-community-mail-c6d35dfd.json')
 expected=json.dumps({'source':sha(source),'archive':sha(result),'size':len(source)}).encode()
 if not receipt.exists():
  with receipt.open('xb') as f:
   os.fchown(f.fileno(),0,pwd.getpwuid(988).pw_gid)
   os.fchmod(f.fileno(),0o640)
   f.write(expected)
   f.flush()
   os.fsync(f.fileno())
 need(read(receipt)==expected,168)


PY
