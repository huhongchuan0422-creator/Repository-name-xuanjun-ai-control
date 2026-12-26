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
for k in ('pr122_customer_ops','saas_settlement','saas_monthly_gateway','enterprise_case_provider'):
    n='scripts/'+k+'.py'
    p=root/n
    if n not in rows or p.resolve()!=p or not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=rows[n]['sha256']:sys.exit(91)
t=(root/'scripts/pr122_customer_ops.py').read_text('utf8')
if t.count("result['message']=drain_message(c,p)")!=1 or t.count("if args.action=='worker':")!=1:sys.exit(92)
def field(unit,key):
    return subprocess.check_output(['systemctl','show','--value','-p',key,'xuanjun-customer-delivery.'+unit],stderr=subprocess.DEVNULL,timeout=8).decode().strip()
if field('timer','ActiveState')!='active':sys.exit(93)
if field('service','User')!='xuanjun-customer':sys.exit(94)
start=field('service','ExecStart')
if 'pr122_customer_ops' not in start or ' worker' not in start:sys.exit(95)
PY
