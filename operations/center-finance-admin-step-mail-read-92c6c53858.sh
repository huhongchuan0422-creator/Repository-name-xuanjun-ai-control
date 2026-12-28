#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import sqlite3,time,subprocess
from pathlib import Path
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
assert db.resolve()==db and db.is_file()
with sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=5) as con:
    con.execute('PRAGMA query_only=ON')
    now=int(time.time())
    rows=con.execute('SELECT status,COUNT(*) FROM outbox WHERE kind=? AND created>=? GROUP BY status',('ADMIN_STEP',now-3600)).fetchall()
    allowed={'PENDING','SENT','FAILED','CANCELLED','UNKNOWN','SENDING'}
    for status,num in rows:
        print('MAIL_STATE',status if status in allowed else 'OTHER',num)
PY
