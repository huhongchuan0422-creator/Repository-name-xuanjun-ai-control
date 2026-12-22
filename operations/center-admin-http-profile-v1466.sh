#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,stat,json,pwd,hashlib,re,subprocess,ast
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
root=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')
def read(p):
 if p.resolve()!=p or not p.is_file() or p.stat().st_size>33554432:raise ValueError()
 return p.read_bytes()
def sha(p):
 try:return hashlib.sha256(read(p)).hexdigest()
 except Exception:return 'UNAVAILABLE' if p.exists() else 'MISSING'
def snap():
 return {n:sha(app/n) for n in ['CUSTOMER_MANIFEST.json']+['scripts/'+n+'.py' for n in ('pr122_customer_core','workspace','public_market','service_balance','pr122_customer_http')]}
d=snap()
m=d['CUSTOMER_MANIFEST.json']
hits=[]
active=0
for p in root.iterdir():
 try:
  if not re.fullmatch('[a-z0-9-]{1,88}-[a-f0-9]{16}',p.name):continue
  if read(p/'state').strip()!=b'ACTIVE':continue
  active+=1
  new=json.loads(read(p/'plan'))['new']
  if new==m and len(m)==64:hits.append(p.name)
 except Exception:continue
d.update(matches=hits,active=active)
unit='xuanjun-customer-center.service'
def pid():return int(subprocess.check_output(['systemctl','show',unit,'-p','MainPID','--value']))
i=pid()
d['profile']='UNKNOWN'
try:
 assert i>1
 folder=Path('/proc')/str(i)/'root'/'run/credentials'/unit
 runtime=json.loads((folder/'runtime.json').read_bytes())
 val=runtime.get('deployment_profile')
 code=read(app/'scripts/pr122_customer_profile.py').decode()
 ops=read(app/'scripts/pr122_customer_ops.py').decode()
 tree=ast.parse(ops)
 def linked(fn):
  src=ast.unparse(fn)
  selected="selected = runtime_profile(config)" in src
  opts="'deployment_profile': selected" in src or "options['deployment_profile'] = selected" in src
  serve=any(isinstance(n,ast.Call) and ast.unparse(n.func).split('.')[-1]=='serve' and any((k.arg is None and ast.unparse(k.value)=='options' and opts) or (k.arg=='deployment_profile' and ast.unparse(k.value)=='selected') for k in n.keywords) for n in ast.walk(fn))
  return selected and serve
 d['forwarded']=any(linked(n) for n in tree.body if isinstance(n,ast.FunctionDef))
 d['scripts/pr122_customer_ops.py']=sha(app/'scripts/pr122_customer_ops.py')
 d['scripts/pr122_customer_profile.py']=sha(app/'scripts/pr122_customer_profile.py')
 if 'deployment_profile' not in runtime:
  if re.search(r"""FULL\s*=\s*['"]FULL['"]""",code) and re.search(r"""get\(['"]deployment_profile['"],\s*FULL\)""",code):d['profile']='DEFAULT_FULL'
 elif val in ('FULL','OFFICIAL_LOGIN_ONLY_V1','ACCOUNT_GEO_V1','ACCOUNT_GEO_TRIAL_V1'):d['profile']=val
 else:d['profile']='OTHER'
except Exception:pass
d['stable']=i==pid() and i>1 and all(d[n]==v for n,v in snap().items())
fd=os.open('/tmp/xj-sh-capacity-centerparent1466-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
