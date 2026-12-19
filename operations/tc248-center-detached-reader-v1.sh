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
PYimport hashlib,types
source="\"\"\"Read-only PR122 projection. No task database, signing key or customer session required.\"\"\"\nimport hashlib\nimport json\n\n\ndef _digest(value):\n    return hashlib.sha256(json.dumps(value,separators=(',',':'),ensure_ascii=False).encode()).hexdigest()\n\n\ndef _handle(scope,ref,revision):\n    return _digest(['pr122-execution-v1',scope,ref,revision])\n\n\ndef authority_decisions(c,requests):\n    \"\"\"Read only the indicated projects in one committed Center snapshot.\"\"\"\n    if c.db.in_transaction:raise RuntimeError('AUTHORITY_NOT_COMMITTED')\n    decisions={}\n    c.db.execute('BEGIN')\n    try:\n        latest=int(c.db.execute(\"SELECT v FROM settings WHERE k='authority_revision'\").fetchone()[0])\n        for request in requests:\n            key,revision,pid=(request[k] for k in ('handle','revision','project'))\n            decisions[key]='UNRESOLVED'\n            if revision>latest:\n                continue\n            row=c.db.execute(\"\"\"SELECT p.owner,h.payload,p.payload,p.active,p.tenant FROM project_history h\n                JOIN projects p ON p.id=h.project WHERE h.revision=? AND p.id=?\"\"\",\n                (revision,pid)).fetchone()\n            if not row:continue\n            owner,payload,current,enabled,tenant=row\n            def matches(blob):\n                data=json.loads(c.decrypt(blob,'project:'+pid))\n                scope=_digest(['pr122-order-v1',tenant,data['customer'],pid,\n                                              data['contract_ref'],owner])\n                return (data['id']==pid and data['tenant']==tenant and\n                        _handle(scope,data['order_ref'],revision)==key)\n            if not matches(payload):continue\n            decisions[key]='CURRENT' if enabled and matches(current) else 'WITHDRAWN'\n    finally:\n        c.db.rollback()\n    return dict(revision=latest,decisions=decisions)\n\n"
assert hashlib.sha256(source.encode()).hexdigest()=='431d1bbb21db56dcc4d13d071713f7fa2bce1b50a204b444fe5bbc53087106c6'
namespace={}
exec(compile(source,'center_authority.py','exec'),namespace)
assert db.execute("PRAGMA query_only").fetchone()[0]==1
revision=int(db.execute("SELECT v FROM settings WHERE k='authority_revision'").fetchone()[0])
assert revision>=0
check=namespace['authority_decisions']
reader=types.SimpleNamespace(db=db)
assert check(reader,[])==dict(revision=revision,decisions={})
# No customer queries. Negative fixture only targets a revision which cannot exist.
assert db.execute("SELECT 1 FROM project_history WHERE revision=-1 LIMIT 1").fetchone() is None
assert check(reader,[dict(handle='absent',revision=-1,project='tc248-no-such-project')])==dict(revision=revision,decisions={'absent':'UNRESOLVED'})
assert not db.in_transaction and db.total_changes==0
db.close()
PY