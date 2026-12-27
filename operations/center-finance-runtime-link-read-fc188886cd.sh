#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import json,hashlib,subprocess
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
index={v['path']:v['sha256'] for v in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
def file(name):
    key='scripts/enterprise_'+name+'.py'
    path=app/key
    if path.resolve()!=path or not path.is_file():return None
    result=hashlib.sha256(path.read_bytes()).hexdigest()
    if index.get(key)!=result:raise SystemExit(121)
    return result
def active(name):
    return subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-'+name+'.service'],capture_output=True,timeout=5).returncode==0
b=file('bindings')
l=file('listener')
mask=0
if b!='e2299eb8d0443da82560402b4335934b7543890545a13c2c2d6f569b081d39fa':mask|=1
if l!='b1216f9418835f684ce161e1962cc613c14b25cede121b07fffa701078fe80fe':mask|=2
if not active('customer-center'):mask|=4
if not Path('/run/xuanjun-customer-api/enterprise.sock').is_socket():mask|=8
if active('enterprise-api'):mask|=16
if Path('/run/xuanjun-enterprise-api/http.sock').is_socket():mask|=32
d=Path('/run/credentials/xuanjun-customer-center.service')
if not all(p.is_file() and not p.is_symlink() and p.stat().st_size for p in
           [d/('enterprise-model'+s) for s in ('.json','-ca.pem','-client.pem','-key.pem')]):mask|=64
raise SystemExit(mask)
PY
