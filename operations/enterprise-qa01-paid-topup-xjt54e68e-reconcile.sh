#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import subprocess
from pathlib import Path
unit='xj-qa01-paid-topup-reconcile'
pid=int(subprocess.check_output(['systemctl','show','-p','MainPID','--value','xuanjun-customer-center.service']))
if pid<=1:raise SystemExit(71)
live=Path('/proc')/str(pid)/'root/run/credentials/xuanjun-customer-center.service'
root=Path('/var/lib/xj-enterprise-wechat-intake/recipient/7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092')
names=('enterprise-wechat-native.json','enterprise-wechat-signing-key.pem','enterprise-wechat-public-key.pem')
runtime=live/'runtime.json'
if not runtime.is_file():
 p=Path('/etc/xuanjun-customer-center/runtime.json')
 if not p.is_file() or p.is_symlink() or p.stat().st_uid!=0:raise SystemExit(72)
 runtime=p
check='''import hashlib,json,os,sys
from pathlib import Path
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts import center_stored
from scripts.enterprise_native_transport import load_native_transport
from scripts.pr122_customer_ops import factory
folder=Path(os.environ['CREDENTIALS_DIRECTORY'])
config=json.loads((folder/'runtime.json').read_bytes())
t=load_native_transport(folder)
c=factory(config,mail_configuration=None,defer_delivery=True)
number='XJT54e68e80adeacefe0880db272d5a'
try:
 with c.tx():
  row=c.db.execute('SELECT * FROM center_stored_wechat_orders WHERE out_trade_no=?',(number,)).fetchone()
  if row is None or row['amount_minor']!=1 or row['merchant']!='1011288027' or hashlib.sha256(row['uid'].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':
   raise SystemExit(25)
  uid=row['uid']
 for _ in range(2):
  result=center_stored.reconcile_wechat_topup(c,uid,number,t)
  if result.get('providerState')!='SUCCESS':raise SystemExit(26)
  if result['wallet']['availableBalance']!=1:raise SystemExit(27)
 with c.tx():
  bills=center_stored.wechat_topup_history(c,uid,0,c.now()+1)
  matches=[bill for bill in bills if bill['reference']==number]
  if len(matches)!=1 or matches[0]['amount']!=1:raise SystemExit(28)
finally:
 c.db.close()
'''
result=subprocess.run(['/usr/bin/systemd-run','--wait','--quiet','--unit='+unit,'--property=User=xuanjun-customer','--property=NoNewPrivileges=yes',
                '--property=LoadCredential=runtime.json:'+str(runtime),
                *['--property=LoadCredential='+n+':'+str(root/n) for n in names],
                '/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c',check],
               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=38)
if result.returncode:
 status=subprocess.check_output(['/usr/bin/systemctl','show','-p','ExecMainStatus','--value',unit]).strip()
 subprocess.run(['/usr/bin/systemctl','reset-failed',unit],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 raise SystemExit(110+int(status) if status.isdigit() else 199)
PY
