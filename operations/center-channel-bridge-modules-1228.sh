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
def sources(ids):
 names=set()
 for pid in ids:
  if not pid.isdigit() or int(pid)<2:continue
  proc=Path('/proc',pid)
  argv=(proc/'cmdline').read_bytes().split(b'\0')
  candidates=[]
  for i,arg in enumerate(argv):
   if re.fullmatch(rb'[a-zA-Z0-9_./-]+\.py',arg):candidates.append(proc/'cwd'/arg.decode())
   if i and (argv[i-1]==b'-m' or b':' in arg) and re.fullmatch(rb'[a-zA-Z_][a-zA-Z0-9_.]*(?::[a-zA-Z_]+)?',arg):
    m=arg.decode().split(':')[0].replace('.','/')
    candidates.extend([proc/'cwd'/(m+'.py'),proc/'cwd'/m/'__main__.py'])
  for src in candidates:
   if src.is_file() and src.stat().st_size<3000000:
    import ast
    try:tree=ast.parse(src.read_bytes())
    except (SyntaxError,ValueError):continue
    for n in ast.walk(tree):
     if isinstance(n,ast.ImportFrom):names.add(n.module or '')
     if isinstance(n,ast.Import):names.update(x.name for x in n.names)
     if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)):names.add(n.name)
     if isinstance(n,ast.Attribute):names.add(n.attr)
 return ' '.join(sorted(names)).lower()
a,b,c=sources(pids),sources(feishu),sources({bridge})
def uses(s):return bool(re.search('provider_neutral|domestic_bridge|customer_context|common_brain|commonbrain',s))
ad=('telegram' in a)
bd=bool(re.search('feishu|lark',b))
def executable(group):
 return any((Path('/proc',pid,'exe').resolve().name.startswith('python')) for pid in group if pid.isdigit() and int(pid)>1)
bits=[bool(a),bool(b),uses(a),uses(b),ad,bd,executable(feishu)]
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
