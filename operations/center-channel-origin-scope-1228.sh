#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import subprocess,json,stat,sys
from pathlib import Path
def active(unit):
 return subprocess.call(['systemctl','is-active','--quiet','xuanjun-customer-'+unit+'.service'])==0
if not active('center'):sys.exit(10)
pid=int(subprocess.check_output(['systemctl','show','xuanjun-customer-center.service','-p','MainPID','--value']))
if pid<=1:sys.exit(11)
root=Path('/proc',str(pid),'root')
runtime=root/'etc/xuanjun-customer-center/runtime.json'
if not runtime.is_file():sys.exit(12)
config=json.loads(runtime.read_bytes())
profile=config.get('deployment_profile','FULL')
units=subprocess.check_output(['systemctl','list-units','--type=service','--state=active','--no-pager','--no-legend'],text=True)
names=[line.split()[0].lower() for line in units.splitlines() if line.strip()]
def has(*terms):
 return any(any(term in n for term in terms) for n in names)
bits=[profile=='FULL',profile=='ACCOUNT_GEO_TRIAL_V1',has('feishu','lark'),has('telegram'),has('customer-service','support','kefu','customer-ai'),has('openclaw','chatbot','customer-bot')]
sys.exit(100+sum(1<<i for i,v in enumerate(bits) if v))
PY
