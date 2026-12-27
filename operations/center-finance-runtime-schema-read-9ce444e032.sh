#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import ast,io,json,sqlite3,zipfile
pin='7e2396a89ccef0fb757c1aef4526db5a0b193ed7b39059861f02344256db67a2'
blob=(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')).read_bytes()
if sha256(blob).hexdigest()!=pin:raise SystemExit(124)
expected=sqlite3.connect(':memory:')
with zipfile.ZipFile(io.BytesIO(blob)) as z:
    sources=json.loads(z.read('backend.json'))['after']
    for n in ('model_dispatch','model_policy','general_rules'):
        for node in ast.walk(ast.parse(sources['scripts/'+n+'.py'])):
            if isinstance(node,ast.Constant) and isinstance(node.value,str) and node.value.lstrip().startswith('CREATE TABLE IF NOT EXISTS '):
                expected.execute(node.value)
tables=[t for t, in expected.execute("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'")]
if len(tables)!=5:raise SystemExit(125)
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
db.execute('PRAGMA trusted_schema=OFF')
db.execute('BEGIN')
def shape(c,name):
    return c.execute('SELECT name,type,"notnull",pk,hidden FROM pragma_table_xinfo(?) ORDER BY cid',(name,)).fetchall()
for t in tables:
    if shape(db,t) and shape(db,t)!=shape(expected,t):raise SystemExit(126)
wallet=Path('/usr/local/lib/xuanjun-customer-center/scripts/center_stored.py').read_bytes()
defs={n.name for n in ast.parse(wallet).body if isinstance(n,ast.FunctionDef)}
code=0
if 'read' not in defs:code|=1
if 'install' not in defs:code|=2
if 'credit_wechat_topup' not in defs:code|=4
if 'first_enterprise_topup' not in defs:code|=8
if b'center_stored_chat_billing' in wallet:code|=16
if b'center_stored_wechat_enterprise' not in wallet:code|=32
if b'LIMIT=9007199254740991' not in wallet:code|=64
raise SystemExit(code)
PY
