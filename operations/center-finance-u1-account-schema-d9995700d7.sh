#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import sqlite3
with sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True,timeout=5) as db:
 db.execute('PRAGMA query_only=ON')
 db.execute('BEGIN')
 tables={x[0] for x in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
 required=[{x} for x in ('customer_feedback','enterprise_brand_orders','enterprise_charges','enterprise_branding','enterprise_nickname_orders','enterprise_login_slogan','enterprise_employees')]
 missing=sum(1<<i for i,group in enumerate(required) if not group<=tables)
 db.rollback()
if missing:raise SystemExit(40+missing)
PY
