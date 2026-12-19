#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import sqlite3,subprocess,pathlib
service='xuanjun-customer-center.service'
subprocess.run(['/usr/bin/systemctl','is-active','--quiet',service],check=True)
p=pathlib.Path('/var/lib/xuanjun-customer-center/center.sqlite')
if not p.is_file() or p.resolve()!=p:raise SystemExit(31)
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=2)
db.execute('PRAGMA query_only=ON')
db.execute('BEGIN')
tables={row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type IN ('table','view')")}
if not {'projects','project_history','settings','audit'}<=tables:raise SystemExit(32)
facts=[
 db.execute('SELECT 1 FROM projects WHERE active=1 LIMIT 1').fetchone(),
 db.execute("SELECT 1 FROM audit WHERE event='AUTHORITY_SYNC' LIMIT 1").fetchone(),
 db.execute("SELECT 1 FROM settings WHERE k='authority_revision' AND CAST(v AS INTEGER)>0").fetchone(),
 tables & {'delivery_mandates','order_grants','common_order_execution','execution_authority','order_authority'},
 tables & {'order_events','order_authority_outbox','execution_outbox','task_center_outbox'},
 db.execute("SELECT 1 FROM sqlite_master m JOIN pragma_table_info(m.name) x WHERE m.type='table' AND x.name IN ('execution_seats','execution_project','execution_source','execution_workspace') LIMIT 1").fetchone()]
db.close()
if any(facts):raise SystemExit(64+sum(1<<i for i,v in enumerate(facts) if v))
PY