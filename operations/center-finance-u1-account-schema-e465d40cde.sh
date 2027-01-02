#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import sqlite3
with sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True,timeout=5) as db:
 db.execute('PRAGMA query_only=ON')
 db.execute('BEGIN')
 tables={x[0] for x in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
 required=[{x} for x in ('web23_voucher_owner','web23_ref_base','web23_invite_ticket','web23_voucher','web23_redemption','web23_checkout','xj_service_commission')]
 missing=sum(1<<i for i,group in enumerate(required) if not group<=tables)
 db.rollback()
if missing:raise SystemExit(40+missing)
PY
