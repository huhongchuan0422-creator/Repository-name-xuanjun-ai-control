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
bits=[False]*7
for pid in pids:
 proc=Path('/proc',pid)
 cg=(proc/'cgroup').read_text()
 bits[0]=True
 bits[1]|=bool(re.search('feishu|lark',cg,re.I))
 bits[2]|=bool(re.search('support|kefu|customer-service|customer-ai|csai',cg,re.I))
 bits[3]|='xuanjun-customer-center.service' in cg
 exe=(proc/'exe').resolve().name
 bits[4]|=exe.startswith('python')
 bits[5]|=exe=='node'
 for arg in (proc/'cmdline').read_bytes().split(b'\0'):
  if re.fullmatch(rb'[a-zA-Z0-9_./-]+\.(js|py|mjs|cjs)',arg):
   src=proc/'cwd'/arg.decode()
   if src.is_file() and src.stat().st_size<2000000:
    code=src.read_bytes().lower()
    bits[6]|=b'telegram' in code and (b'feishu' in code or b'lark' in code)
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
