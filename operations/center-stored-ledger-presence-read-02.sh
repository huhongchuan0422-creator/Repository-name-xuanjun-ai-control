#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
runuser -u xuanjun-customer -- /usr/bin/python3 -IB - <<'PY'
import sqlite3
from pathlib import Path
p=Path('/var/lib/xuanjun-customer-center/center.sqlite')
if p.resolve()!=p or not p.is_file():raise SystemExit(29)
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True)
db.execute('PRAGMA query_only=ON')
db.execute('BEGIN')
tables={r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
if 'center_stored_accounts' in tables:raise SystemExit(42)
if any(any(w in name.lower() for w in ('stored','prepaid','wallet','balance','cashier','deposit','recharge','credit')) for name in tables):raise SystemExit(43)
if 'web23_pack_owner' in tables:raise SystemExit(44)
db.close()
