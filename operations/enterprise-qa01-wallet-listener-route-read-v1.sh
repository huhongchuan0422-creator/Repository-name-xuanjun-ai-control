#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,re,socket,subprocess
from pathlib import Path
pid=int(subprocess.check_output(['systemctl','show','-p','MainPID','--value','xuanjun-customer-center.service']))
if pid<=1:raise SystemExit(61)
flags=0
proc=Path('/proc')/str(pid)
root=proc/'root/run/credentials/xuanjun-customer-center.service'
if (root/'enterprise-wechat-wallet.json').is_file():flags|=1
cfg=subprocess.check_output(['/usr/sbin/nginx','-T'],stderr=subprocess.DEVNULL).decode()
loc=re.search(r'location\s*=\s*/customer/center/api/enterprise\s*\{([^}]*)\}',cfg)
if loc:
 if 'xuanjun-customer-api/enterprise.sock' in loc[1]:flags|=2
 if 'xuanjun-enterprise-api/http.sock' in loc[1]:flags|=4
if (Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_http.py').read_text().count('providers=load_enterprise_wallet(directory,providers)')==1):flags|=8
cmd=(proc/'cmdline').read_bytes()
if b'/usr/local/lib/xuanjun-customer-center/boot.py' in cmd:flags|=16
ids=set()
for fd in (proc/'fd').iterdir():
 try:
  m=re.fullmatch(r'socket:\[(\d+)\]',os.readlink(fd))
  if m:ids.add(m[1])
 except FileNotFoundError:pass
for line in (proc/'net/unix').read_text().splitlines()[1:]:
 cols=line.split()
 if len(cols)>=8 and cols[6] in ids and cols[7].endswith('enterprise.sock'):flags|=32
raise SystemExit(110+flags)
PY
