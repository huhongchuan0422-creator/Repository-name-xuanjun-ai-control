#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import json,re,subprocess,os
allunits=subprocess.check_output(['systemctl','list-units','--type=service','--state=running','--plain','--no-legend'],text=True)
units=[x.split()[0] for x in allunits.splitlines() if x.strip()]
rx='feishu|lark|telegram|support|kefu|chatbot|customer[-_]?service|ai[-_]?cs'
facts={}
for unit in units:
 if re.search(rx,unit,re.I) and re.fullmatch('[A-Za-z.-]{3,75}',unit):
  facts[unit]=[]
  pid=subprocess.check_output(['systemctl','show',unit,'-p','MainPID','--value'],text=True).strip()
  if pid.isdigit() and int(pid)>1:
   for a in Path('/proc',pid,'cmdline').read_bytes().decode(errors='ignore').split(chr(0)):
    if re.fullmatch('(/[a-zA-Z0-9_.-]+){1,9}[.](js|cjs|py|mjs)',a) and not re.search('key|secret|token|password|[a-zA-Z0-9]{24}',a):facts[unit].append(a)
data=subprocess.run(['nginx','-T'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=8).stdout.decode(errors='ignore')
routes=[]
for path,body in re.findall(r'(?m)^\s*location\s+([^{}\n]{1,160})\{([^{}]{0,3000})\}',data):
 if not re.search(rx,path,re.I):continue
 match=re.search(r'proxy_pass\s+https?://(127\.0\.0\.1:\d+|localhost:\d+|[a-zA-Z_-]+|unix:/run/[a-zA-Z0-9._/-]+)',body)
 routes.append([re.sub('[^a-zA-Z0-9._/-]','',path)[:65] if not re.search('[0-9]{5,}|[a-zA-Z0-9]{18}',path) else 'masked',match[1] if match else 'static-or-other'])
p=Path('/var/tmp/xj-csai-1227-routes-v1.json')
with p.open('x') as f:
 os.fchmod(f.fileno(),0o644);json.dump(dict(services=facts,routes=routes[:18]),f)
PY