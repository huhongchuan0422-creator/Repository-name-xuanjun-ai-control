#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,pwd,subprocess,json,re,ast,hashlib,stat
from pathlib import Path
p=Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_ops.py')
assert p.resolve()==p
b=p.read_bytes()
f,=[n for n in ast.parse(b).body if isinstance(n,ast.FunctionDef) and n.name=='factory']
d={'factory_keyword':any(a.arg=='defer_delivery' for a in f.args.args+f.args.kwonlyargs),'factory_kwargs':bool(f.args.kwarg),'ops_same':hashlib.sha256(b).hexdigest()=='d9bb1b227d96e525e89d5174f11a7d55b306a96a9d3c01c7eabcae214a034af0'}
units=subprocess.check_output(['systemctl','list-unit-files','--no-legend','--type=service','--plain'],text=True)
selected=[x.split()[0] for x in units.splitlines() if x.strip() and re.fullmatch(r'xuanjun-[\w@.-]*(?:enterprise|customer|center)[\w@.-]*\.service',x.split()[0])]
d.update(qa_units=0,credential_binding=0,credential_active=0,enterprise_units=0)
for unit in selected:
 if re.search('qa|isolated|sandbox|test',unit):d['qa_units']+=1
 if 'enterprise' in unit:d['enterprise_units']+=1
 lines=subprocess.run(['systemctl','cat',unit],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True).stdout
 if any(re.match(r'^\s*LoadCredential(?:Encrypted)?=enterprise-runtime\.json[:\s]',x) for x in lines.splitlines()):d['credential_binding']+=1
 p=Path('/run/credentials')/unit/'enterprise-runtime.json'
 if p.is_file() and not p.is_symlink():
  st=p.stat()
  if st.st_uid==pwd.getpwnam('xuanjun-customer').pw_uid and not st.st_mode&0o077:d['credential_active']+=1
d['socket']=Path('/run/xuanjun-enterprise-api/http.sock').is_socket()
fd=os.open('/tmp/xj-sh-capacity-enterprise1471-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
