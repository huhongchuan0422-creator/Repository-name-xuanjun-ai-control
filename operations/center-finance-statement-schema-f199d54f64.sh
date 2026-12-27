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
import sqlite3
with sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True) as db:
 tables={x[0] for x in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
flags=[src.count("result['wallet']=wallet")==1, "current(c,reference)" in src, "with c.tx():" in src, "enterprise_stored_invalid_sessions" in tables,"enterprise_stored_order_owners" in tables, "enterprise_stored_payments" in tables]
raise SystemExit(50+sum(1<<i for i,v in enumerate(flags) if v))
PY
