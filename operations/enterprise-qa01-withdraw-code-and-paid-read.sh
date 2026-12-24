#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,subprocess
from pathlib import Path

root=Path('/var/lib/xj-enterprise-wechat-intake/recipient/7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092')
names=('enterprise-wechat-native.json','enterprise-wechat-signing-key.pem','enterprise-wechat-public-key.pem')
check='''import hashlib,os,sqlite3,sys
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts.enterprise_native_transport import load_native_transport
number='XJT54e68e80adeacefe0880db272d5a'
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.row_factory=sqlite3.Row
db.execute('PRAGMA query_only=ON')
o=db.execute('SELECT * FROM center_stored_wechat_orders WHERE out_trade_no=?',(number,)).fetchone()
if o is None or o['amount_minor']!=1 or hashlib.sha256(o['uid'].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':
 raise SystemExit(25)
t=load_native_transport(os.environ['CREDENTIALS_DIRECTORY'])
r=t.query_native(dict(o,sub_mchid=o['merchant'],currency='CNY'))
state=r.get('provider_state')
if state!='SUCCESS':raise SystemExit({'NOTPAY':26,'CLOSED':27,'USERPAYING':28}.get(state,29))
rows=db.execute("""SELECT e.uid,e.delta,e.held_delta,r.transaction_id FROM center_stored_entries e
 JOIN center_stored_wechat_receipts r USING(receipt) WHERE r.order_no=? AND r.merchant=?""",
 (number,o['merchant'])).fetchall()
if not rows:raise SystemExit(30)
if len(rows)!=1 or tuple(rows[0])!=(o['uid'],1,0,r['transaction_id']):raise SystemExit(31)
raise SystemExit(32)
'''
unit='xj-qa01-paid-topup-readback'
subprocess.run(['/usr/bin/systemd-run','--wait','--quiet','--unit='+unit,'--property=User=xuanjun-customer','--property=NoNewPrivileges=yes',
                *['--property=LoadCredential='+n+':'+str(root/n) for n in names],
                '/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c',check],
               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=25)
status=subprocess.check_output(['/usr/bin/systemctl','show','-p','ExecMainStatus','--value',unit]).strip()
subprocess.run(['/usr/bin/systemctl','reset-failed',unit],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
if status!=b'32':raise SystemExit(110+int(status) if status.isdigit() else 199)
release=Path('/var/lib/xj-enterprise-wechat-intake/recipient/wallet-dd8285fa435f/listener-binding-v2').parent/'withdrawal-8027-disabled-7b3641bf4d8b'
if (release/'state').read_bytes()!=b'ACTIVE_DISABLED':raise SystemExit(77)
after=json.loads((release/'after.json').read_text())
if len(after)!=4 or any(hashlib.sha256(Path(name).read_bytes()).hexdigest()!=digest for name,digest in after.items()):
 raise SystemExit(78)
print('ENTERPRISE_8027_DISABLED_AND_ORIGINAL_RECHARGE_VERIFIED')
PY
