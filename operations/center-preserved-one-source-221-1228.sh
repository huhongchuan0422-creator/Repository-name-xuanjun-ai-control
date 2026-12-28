#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,io,json,hashlib,os,pwd,re,stat,tempfile,zipfile
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center')
manifest=root/'CUSTOMER_MANIFEST.json'
baseline=manifest.read_bytes()
files=json.loads(baseline)['files']
info={}
gid=pwd.getpwuid(988).pw_gid
for key in ['cases_route','xj_enterprise_cases']:
 name='scripts/'+key+'.py'
 p=root/name
 rows=[r for r in files if r['path']==name]
 if len(rows)!=1 or not p.is_file() or p.resolve()!=p:raise SystemExit(41)
 data=p.read_bytes()
 digest=hashlib.sha256(data).hexdigest()
 if rows[0]['sha256']!=digest or rows[0]['size']!=len(data):raise SystemExit(42)
 info[key]=digest
if manifest.read_bytes()!=baseline:raise SystemExit(45)
meta=Path('/var/tmp/xj-admin-source-221-1228.json')
with meta.open('xb') as f:
 os.fchown(f.fileno(),0,gid);os.fchmod(f.fileno(),0o640);f.write(json.dumps(info).encode())
PY
