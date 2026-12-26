#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,hashlib,json,subprocess,fcntl
root=Path('/usr/local/lib/xuanjun-customer-center')
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
mf=json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
rows={x['path']:x for x in mf['files']}
for n in ('boot.py','scripts/pr122_customer_ops.py','scripts/saas_settlement.py','scripts/saas_monthly_gateway.py','scripts/enterprise_case_provider.py'):
    p=root/n
    if n not in rows or p.resolve()!=p or not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=rows[n]['sha256']:sys.exit(91)
if 'from scripts.pr122_customer_ops import main' not in (root/'boot.py').read_text('utf8'):sys.exit(92)
def field(unit,key):
    return subprocess.check_output(['systemctl','show','--value','-p',key,'xuanjun-customer-delivery.'+unit],stderr=subprocess.DEVNULL,timeout=8).decode().strip()
if field('timer','ActiveState')!='active':sys.exit(93)
if field('service','User')!='xuanjun-customer':sys.exit(94)
if str(root/'boot.py')+' worker' not in field('service','ExecStart'):sys.exit(95)
if field('service','Result')!='success':sys.exit(96)
PY
