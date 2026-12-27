#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import io,json,zipfile,subprocess
from pathlib import Path
from hashlib import sha256
pin='17feeb970165735fe6938dee7c9f584e17fbab7f2208259d51401054b77a9c21'
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('admin-'+pin)
raw=(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')).read_bytes()
if sha256(raw).hexdigest()!=pin:raise SystemExit(121)
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    def load(name):
        ns={'switch_guard_version':1,'__name__':name}
        exec(compile(z.read(name+'.py'),name,'exec'),ns)
        return ns,json.loads(z.read(name+'.json'))
    backend,bp=load('backend')
    front,fp=load('frontend')

a=(app/'scripts/enterprise_accounts.py').read_text()
b=app/'scripts/enterprise_statement.py'
anchor,injection=backend['STATEMENT_PATCH']
import ast
def eligible(fn):
 return isinstance(fn,ast.FunctionDef) and 'enterprise_ledger.customer_bills(' in ast.get_source_segment(a,fn)
hits=[f for f in ast.parse(a).body if eligible(f)]
if len(hits)!=1:raise SystemExit(43)
src=ast.get_source_segment(a,hits[0])
checks=["member=current(c,reference)['id']","link=linked_account(c,member)","result['wallet']=wallet","if authorize()!=(org,role)","stored_service_payment.annotate(","return result"]
mask=sum(1<<i for i,s in enumerate(checks) if src.count(s)==1)
raise SystemExit(50+mask)
PY
