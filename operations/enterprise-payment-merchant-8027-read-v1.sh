#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,sqlite3
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center/scripts')
names=set()
for p in root.glob('*.py'):
 if not p.is_file() or p.stat().st_size>2000000:continue
 try:tree=ast.parse(p.read_bytes())
 except SyntaxError:continue
 names.update(n.name for n in ast.walk(tree) if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)))
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
tables={r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
matches=False
for table in tables:
 if not any(k in table.lower() for k in ('merchant','payment','binding')):continue
 for col, in db.execute('SELECT name FROM pragma_table_info(?)',(table,)):
  if col.lower() not in ('mchid','merchant_id','merchant_no','sp_mchid','sub_mchid'):continue
  q=lambda x:'"'+x.replace('"','""')+'"'
  if db.execute(f'SELECT 1 FROM {q(table)} WHERE CAST({q(col)} AS TEXT)=? LIMIT 1',('1011288027',)).fetchone():matches=True
bits=int(matches)+2*int('enterprise_checkout' in names)+4*int('enterprise_statement' in names)
raise SystemExit(70+bits)
PY
