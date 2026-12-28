#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import subprocess,re,sys
raw=subprocess.check_output(['nginx','-T'],stderr=subprocess.DEVNULL,text=True)
raw=re.sub(r'(?m)#.*$','',raw)
paths=re.findall(r'(?m)^\s*location\s+([^{}\n]{1,220})\{([^{}]*(?:\{[^{}]*\}[^{}]*)*)\}',raw)
found=[body for path,body in paths if re.search(r'^\s*(?:=\s*|\^~\s*)?/telegram-webhook',path)]
from pathlib import Path
chunks=dict(re.findall(r'(?ms)^# configuration file ([^\n]+):\n(.*?)(?=^# configuration file |\Z)',subprocess.check_output(['nginx','-T'],stderr=subprocess.DEVNULL,text=True)))
texts=set(found)
for _ in range(4):
 for t in list(texts):
  for name in re.findall(r'\binclude\s+([^;\s]+)\s*;',t):
   name=name.strip('"').strip("'")
   if name in chunks:texts.add(chunks[name])
   elif '/etc/nginx/'+name in chunks:texts.add(chunks['/etc/nginx/'+name])
blob=re.sub(r'(?m)#.*$','','\n'.join(texts))
ss=subprocess.check_output(['ss','-H','-lntp'],text=True)
ports=re.findall(r'proxy_pass\s+https?://(?:localhost|127\.0\.0\.1):(\d+)',blob)
pids=set()
for line in ss.splitlines():
 if len(line.split())>3 and line.split()[3] in {a+':'+p for a in ('127.0.0.1','0.0.0.0','*') for p in ports}:
  pids.update(re.findall('pid=([0-9]+)',line))
units=subprocess.check_output(['systemctl','list-units','--type=service','--state=running','--plain','--no-legend'],text=True)
def main(unit):
 return subprocess.check_output(['systemctl','show',unit,'-p','MainPID','--value'],text=True).strip()
bridge=main('provider-neutral-domestic-bridge.service')
feishu={main(l.split()[0]) for l in units.splitlines() if l.strip() and re.search('feishu|lark',l.split()[0],re.I)}
def contexts(ids):
 result=set()
 for pid in ids:
  if not pid.isdigit() or int(pid)<2:continue
  for fd in Path('/proc',pid,'fd').glob('*'):
   try:
    if fd.resolve().name=='customer_context.db':
     st=fd.stat()
     result.add((st.st_dev,st.st_ino))
   except OSError:pass
 return result
a,b,c=contexts({bridge}),contexts(feishu),contexts(pids)
bits=[bridge.isdigit() and int(bridge)>1,bridge in pids,bool(a),bool(b),bool(a&b),bool(feishu&pids),bool(c)]
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
