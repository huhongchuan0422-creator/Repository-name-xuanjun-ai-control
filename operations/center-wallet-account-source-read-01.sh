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
if 'web23_pool' not in tables:raise SystemExit(31)
if 'web23_pack_policy' not in tables:raise SystemExit(32)
if not {'web23_pack_owner','web23_pack_orders','web23_pack_debit','web23_pack_refund'}<=tables:raise SystemExit(33)
if not db.execute("SELECT 1 FROM web23_pool WHERE id=1").fetchone():raise SystemExit(34)
if not db.execute("SELECT 1 FROM web23_pack_policy WHERE id=1").fetchone():raise SystemExit(35)
db.close()
PY