#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import subprocess,re,sys
raw=subprocess.check_output(['nginx','-T'],stderr=subprocess.DEVNULL,text=True)
ss=subprocess.check_output(['ss','-H','-lntp'],text=True)
pid=int(subprocess.check_output(['systemctl','show','xuanjun-customer-center.service','-p','MainPID','--value']))
def resolve(name):
 blocks=re.findall(r'(?m)^\s*location\s+([^{}\n]{1,200})\{([^{}]{0,5000})\}',raw)
 targets=set();found=False
 for path,body in blocks:
  if not re.search(name,path,re.I):continue
  found=True
  for target in re.findall(r'(?m)^\s*proxy_pass\s+https?://([^/; \n]+)',body):
   targets.add(target)
   if re.fullmatch('[a-zA-Z0-9_-]+',target):
    for up in re.findall(r'upstream\s+'+re.escape(target)+r'\s*\{([^}]+)\}',raw):
     targets.update(re.findall(r'server\s+([^;\s]+)',up))
 pids=set()
 for t in targets:
  hit=re.fullmatch(r'(?:localhost|127\.0\.0\.1):(\d+)',t)
  if not hit:continue
  for line in ss.splitlines():
   fields=line.split()
   if len(fields)>3 and fields[3] in ('127.0.0.1:'+hit[1],'0.0.0.0:'+hit[1],'*:'+hit[1]):
    pids.update(int(x) for x in re.findall('pid=([0-9]+)',line))
 return found,targets,pids
a,b,c=resolve('^\\s*(?:=\\s*|\\^~\\s*)?/telegram-webhook')
d,e,f=resolve('feishu|lark')
bits=[a,bool(b),bool(c),d,bool(f),bool(c&f),pid in c|f]
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
