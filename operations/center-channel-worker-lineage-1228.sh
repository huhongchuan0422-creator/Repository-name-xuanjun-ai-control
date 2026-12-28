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
bits=['18080' in ports,False,False,False,False,False,False]
for pid in pids:
 proc=Path('/proc',pid)
 args=(proc/'cmdline').read_bytes().lower()
 bits[1]|=b'provider_neutral' in args or b'provider-neutral' in args
 bits[2]|=b'telegram' in args
 bits[3]|='v8-domestic-operations' in str((proc/'cwd').resolve()) or b'v8-domestic-operations' in args
 for fd in (proc/'fd').iterdir():
  try:bits[4]|=fd.resolve().name=='customer_context.db'
  except (OSError,RuntimeError):pass
 bits[5]|=b'canary' in args
 bits[6]|=b'pr122_customer' in args
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
