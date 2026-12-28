#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import sqlite3,time,subprocess
from pathlib import Path
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
assert db.resolve()==db and db.is_file()
with sqlite3.connect(db.as_uri()+'?mode=ro',uri=True,timeout=5) as con:
    con.execute('PRAGMA query_only=ON')
    con.execute('BEGIN')
    row=con.execute("SELECT id,status FROM outbox WHERE kind='ADMIN_STEP' AND at>=? ORDER BY at DESC,rowid DESC LIMIT 1",(int(time.time())-1800,)).fetchone()
    if not row:
        raise SystemExit(200)
    provider=None
    if con.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='mail_provider_attempts'").fetchone():
        result=con.execute("SELECT outcome FROM mail_provider_attempts WHERE message_key=? ORDER BY created DESC,rowid DESC LIMIT 1",('outbox:'+row[0],)).fetchone()
        provider=result[0] if result else None
    if provider in ('ACCEPTED','DELIVERED'):
        raise SystemExit(201 if provider=='ACCEPTED' else 202)
    if provider in ('DEFINITE_REJECTED','UNKNOWN'):
        raise SystemExit(203 if provider=='DEFINITE_REJECTED' else 204)
    if row[1]=='SENT':
        raise SystemExit(205)
    if row[1]=='PENDING':
        active=subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-customer-delivery.timer'],check=False,capture_output=True,timeout=5)
        raise SystemExit(206 if active.returncode==0 else 207)
    raise SystemExit({'CANCELLED':208,'FAILED':209,'UNKNOWN':210,'SENDING':211}.get(row[1],212))
PY
