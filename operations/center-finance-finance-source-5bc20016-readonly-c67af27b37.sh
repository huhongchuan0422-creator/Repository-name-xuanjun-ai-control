#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import re,sqlite3,sys
source=Path('/var/lib/xuanjun-customer-center/center.sqlite')
if not source.is_file() or source.resolve()!=source:
    sys.exit(31)
db=sqlite3.connect(source.as_uri()+'?mode=ro',uri=True,timeout=5)
db.execute('PRAGMA query_only=ON')
tables={r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'") if re.fullmatch(r'[A-Za-z_][A-Za-z_0-9]*',r[0])}
code=100
if 'enterprise_charges' in tables:
    code+=1
if any(re.search(r'payroll|salary|office_expense|tax_expense|operating_expense|general_ledger',name,re.I) for name in tables):
    code+=2
for name in tables:
    cols={row[1] for row in db.execute('PRAGMA table_info("'+name+'")')}
    if 'currency' in cols and cols.intersection({'paid','paid_at','amount','amount_minor','amount_fen','received','settled_at'}):
        if db.execute('SELECT 1 FROM "'+name+'" WHERE currency=? LIMIT 1',('USDT',)).fetchone():
            code+=4
            break
if 'enterprise_finance_inputs_v1' in tables:
    code+=8
sys.exit(code)
PY
