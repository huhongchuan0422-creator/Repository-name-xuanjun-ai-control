#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import sqlite3
with sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True,timeout=5) as db:
 db.execute('PRAGMA query_only=ON')
 db.execute('BEGIN')
 tables={x[0] for x in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
 required={'web23_registration':'at event tenant seq account user','web23_grant_event':'event tenant account units kind','web23_voucher_owner':'tenant user account','web23_ref_base':'tenant user account','members':'user_id active','center_stored_accounts':'uid credit_limit credit_used','center_stored_entries':'uid receipt delta held_delta occurred'}
 missing=sum(1<<i for i,(name,keys) in enumerate(required.items()) if not set(keys.split())<={c[1] for c in db.execute('PRAGMA main.table_info('+name+')')})
 db.rollback()
if missing:raise SystemExit(40+missing)
