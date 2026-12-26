#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,sys,subprocess,hashlib,json,time
from pathlib import Path
def field(unit,key):
    return subprocess.check_output(['systemctl','show','--value','-p',key,'xuanjun-customer-delivery.'+unit],stderr=subprocess.DEVNULL,timeout=8).decode().strip()
def need(v,n):
    if not v:sys.exit(n)
root=Path('/usr/local/lib/xuanjun-customer-center')
mf=json.loads((root/'CUSTOMER_MANIFEST.json').read_bytes())
rows={r['path']:r['sha256'] for r in mf['files']}
def source(f,n):
    p=root/f
    need(p.resolve()==p and p.is_file() and f in rows,n)
    b=p.read_bytes()
    need(hashlib.sha256(b).hexdigest()==rows[f],n)
    return b
need(field('timer','ActiveState')=='active',91)
need(field('service','User')=='xuanjun-customer',92)
need(rows['scripts/saas_monthly_worker.py']=='5b5156a0c82acd223f13a5e4fed1a71140b4041d25d652cba09b85a1504017a6',93)
need(rows['scripts/enterprise_case_worker.py']=='3d0c58ebd8d4d7dda6e1291dfde7f77484bc2723c7d8f3c0b981652bc657ab99',94)
source('scripts/saas_monthly_worker.py',95)
source('scripts/enterprise_case_worker.py',96)
ops=source('scripts/pr122_customer_ops.py',97)
need(b'from scripts.enterprise_case_worker import drain' in ops and b'from scripts.saas_monthly_worker import drain' in ops,98)
need(b'from scripts.pr122_customer_ops import main' in source('boot.py',99),100)
cmd=field('service','ExecStart')
paths=re.findall(r'(/usr/local/libexec/[A-Za-z0-9._-]+[.]py)\s+worker\b',cmd)
need(len(paths)==1,101)
p=Path(paths[0])
need(p.is_file() and p.resolve()==p and p.stat().st_uid==0 and not p.stat().st_mode&0o022 and p.stat().st_size<131072,102)
b=p.read_bytes()
need(hashlib.sha256(b).hexdigest() in ('e5ef55a3c6decf75006199abf1b95717cb398dce375eea76163bce6fca0ca1e2','e01ab2d322224ed1720f50de1dcb217cbdb2c7668f33d4ec0290f2c918879024','9cb9b57d44a01b4393837241741aedbf154ce75e118e5b843165a6cf355980dd') or (b'/usr/local/lib/xuanjun-customer-center' in b and b'/boot.py' in b and b'os.execv' in b and b'worker' in b),103)
start=field('service','ExecMainStartTimestampMonotonic')
for _ in range(27):
    time.sleep(2)
    if field('service','ExecMainStartTimestampMonotonic')!=start and field('service','ActiveState')=='inactive':
        need(field('service','Result')=='success' and field('service','ExecMainStatus')=='0',104)
        sys.exit(0)
sys.exit(105)
PY
