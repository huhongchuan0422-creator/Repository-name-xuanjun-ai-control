#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,io,json,hashlib,os,pwd,re,stat,tempfile,zipfile
from pathlib import Path
import subprocess
gid=pwd.getpwuid(988).pw_gid
r=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,timeout=10)
info={'nginx_ok':r.returncode==0}
for k in ('issued','activity','overview','points'):
 path='/api/public/task-center/'+k+'/v1'
 rows=re.findall(r'location[^\n{]*'+re.escape(path)+r'[^\n{]*\{([^{}]*)\}',r.stdout)
 info[k]={'exact':len(rows),'proxy':sum('proxy_pass' in x for x in rows),'return_503':sum(bool(re.search(r'return\s+503\b',x)) for x in rows)}
meta=Path('/var/tmp/xj-admin-source-orbit-routes-1228.json')
with meta.open('xb') as f:
 os.fchown(f.fileno(),0,gid);os.fchmod(f.fileno(),0o640);f.write(json.dumps(info).encode())
PY
