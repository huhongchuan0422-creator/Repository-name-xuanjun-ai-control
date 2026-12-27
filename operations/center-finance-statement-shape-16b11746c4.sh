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
code=0
if a.count(anchor)==1:code+=1
if injection in a:code+=2
if 'storedMovements' in a:code+=4
if b.is_file():code+=8
if b.is_file() and sha256(b.read_text().encode()).hexdigest()=='89a084155fddf90c904525b7122535700f78c92a8755f06f4abe8cb933d7400f':code+=16
if 'linkedFlows' in a:code+=32
raise SystemExit(40+code)
PY
