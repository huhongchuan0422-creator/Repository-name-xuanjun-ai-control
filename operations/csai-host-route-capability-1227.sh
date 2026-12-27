#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import subprocess
d=Path('/usr/local/lib/xuanjun-customer-center/scripts')
assert d.is_dir()
s=(d/'pr122_customer_providers.py').read_text()
routes=subprocess.check_output(['nginx','-T'],stderr=subprocess.DEVNULL,text=True)
v=0
for i,x in enumerate(['def telegram(','def feishu(']):
 if x in s:v|=1<<i
for i,x in enumerate(['telegram-webhook','feishu','/customer/center/']):
 if x in routes:v|=4<<i
if (d/'cs_unified.py').is_file():v|=32
if subprocess.run(['systemctl','is-active','--quiet','xuanjun-customer-center.service']).returncode==0:v|=64
raise SystemExit(80+v)
PY