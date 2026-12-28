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
providers=config.get('providers',{})
socket=root/'run/xuanjun-customer-ai/reply.sock'
bits=[config.get('deployment_profile')=='FULL',socket.exists() and stat.S_ISSOCK(socket.stat().st_mode),
 bool(providers.get('web_ai')),bool(providers.get('telegram')),bool(providers.get('feishu')),active('delivery')]
sys.exit(100+sum(1<<i for i,v in enumerate(bits) if v))
PY
