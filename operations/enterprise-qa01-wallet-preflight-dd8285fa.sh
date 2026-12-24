#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,io,json,os,pwd,sqlite3,subprocess,tempfile,zipfile
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
digest='dd8285fa435f0aedeba17b621ea3da995b55d72f29996790b7fc62797b5bcb78'
creds=Path('/var/lib/xj-enterprise-wechat-intake/recipient/7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092')
file=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
raw=file.read_bytes()
if file.resolve()!=file or hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit(71)
names={'pr122_customer_http.py','enterprise_accounts.py','pr122_customer_ops.py','center_stored.py','enterprise_native_transport.py'}
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
rows=db.execute("""SELECT a.id,o.id FROM accounts a JOIN enterprise_account_links l ON a.id=l.account
JOIN enterprise_members m ON m.id=l.member JOIN enterprise_orgs o ON o.id=m.org
JOIN center_stored_accounts w ON w.uid=a.id
WHERE a.verified=1 AND m.enabled=1 AND m.role='admin' AND o.name=?""",
('玄钧客户端联调测试企业 01',)).fetchall()
db.close()
if len(rows)!=1 or hashlib.sha256(rows[0][0].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':
 raise SystemExit(72)
org=rows[0][1]
acct=pwd.getpwnam('xuanjun-customer')
with tempfile.TemporaryDirectory(prefix='xj-sh-wallet-preflight-') as temp, zipfile.ZipFile(io.BytesIO(raw)) as z:
 root=Path(temp)
 os.chown(root,0,acct.pw_gid);root.chmod(0o750)
 if len(z.namelist())!=len(names)+1 or set(z.namelist())!=names|{'delta.json'}:raise SystemExit(73)
 m=json.loads(z.read('delta.json'))
 if set(m['before'])!=names or set(m['after'])!=names:raise SystemExit(74)
 for name in names:
  target=app/'scripts'/name
  before=hashlib.sha256(target.read_bytes()).hexdigest() if target.is_file() else None
  after=z.read(name)
  if before!=m['before'][name] or hashlib.sha256(after).hexdigest()!=m['after'][name]:raise SystemExit(75)
  compile(after,name,'exec')
  (root/name).write_bytes(after)
  os.chown(root/name,0,acct.pw_gid);(root/name).chmod(0o640)
 settings=root/'enterprise-wechat-wallet.json'
 settings.write_text(json.dumps(dict(org=org,sp_appid='wx1d5f8873eaea5392',sub_appid='wx1d5f8873eaea5392',
   sub_mchid='1011288027',maximum_fen=1,notify_url='https://xuanjunai.xin/customer/center/wechat/topup-notify')))
 args=['--property=LoadCredential='+name+':'+str(creds/name) for name in (
   'enterprise-wechat-native.json','enterprise-wechat-signing-key.pem','enterprise-wechat-public-key.pem','enterprise-wechat-api-v3.key')]
 args.append('--property=LoadCredential=enterprise-wechat-wallet.json:'+str(settings))
 check="""import os, sys
sys.path.insert(0,sys.argv[1])
import scripts
scripts.__path__=[sys.argv[2],*scripts.__path__]
try:
 from scripts import pr122_customer_http,enterprise_accounts,center_stored
except ModuleNotFoundError:
 raise SystemExit(31)
except ImportError:
 raise SystemExit(32)
from scripts.enterprise_native_transport import load_enterprise_wallet
wallet=load_enterprise_wallet(os.environ['CREDENTIALS_DIRECTORY'],None)
assert wallet.enterprise_topup_limit(wallet.settings['org'])==1
assert wallet.enterprise_topup_limit('unrelated')==0
assert callable(wallet.enterprise_wallet_notification)
"""
 result=subprocess.run(['/usr/bin/systemd-run','--wait','--collect','--quiet','--pipe','--unit=xj-qa01-wallet-candidate-check',
   '--property=User=xuanjun-customer','--property=NoNewPrivileges=yes',*args,
   '/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c',check,str(app),str(root)],
   stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30)
 if result.returncode:raise SystemExit(100+min(result.returncode,99))
PY
