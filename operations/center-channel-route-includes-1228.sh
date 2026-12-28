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
live=any(re.search(r':'+p+r'\s',ss) for p in ports)
bits=[len(texts)>len(set(found)),bool(re.search(r'\bproxy_pass\b',blob)),bool(ports),live,bool(re.search(r'\breturn\s+[45]\d\d',blob)),bool(re.search(r'\b(?:rewrite|try_files|error_page)\b',blob)),bool(re.search(r'\breturn\s+2\d\d',blob))]
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
