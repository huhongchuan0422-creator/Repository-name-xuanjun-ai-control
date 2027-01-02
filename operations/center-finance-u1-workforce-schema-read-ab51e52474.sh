#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import sqlite3,stat,pathlib,contextlib
p=pathlib.Path('/var/lib/xuanjun-customer-center/center.sqlite')
if p.resolve()!=p or not stat.S_ISREG(p.lstat().st_mode):raise SystemExit(80)
with contextlib.closing(sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=5)) as db:
 db.execute('PRAGMA query_only=ON')
 if db.execute('PRAGMA query_only').fetchone()!=(1,):raise SystemExit(81)
 if not db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='enterprise_workforce'").fetchone():raise SystemExit(82)
 cols={r[1] for r in db.execute('PRAGMA table_info(enterprise_workforce)')}
 if not {'org','directory','revision'}<=cols:raise SystemExit(83)
PY
