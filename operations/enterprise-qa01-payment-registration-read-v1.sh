#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import ast,json,sqlite3
from pathlib import Path
root=Path('/usr/local/lib/xuanjun-customer-center/scripts')
for name in ('pr122_customer_ops.py','enterprise_accounts.py','platform_wechat.py'):
 p=root/name
 if p.is_file():
  methods=sorted({n.name for n in ast.walk(ast.parse(p.read_bytes())) if isinstance(n,(ast.FunctionDef,ast.AsyncFunctionDef)) and any(s in n.name for s in ('merchant','checkout','statement','invoice'))})
  print(json.dumps({'file':name,'methods':methods}))
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
for name, in db.execute("SELECT name FROM sqlite_master WHERE type='table'"):
 if any(s in name for s in ('merchant','payment','invoice','collection')):
  print(json.dumps({'table':name,'columns':[r[1] for r in db.execute('SELECT * FROM pragma_table_info(?)',(name,))]}))
PY
