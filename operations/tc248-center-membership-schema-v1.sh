#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import re,sqlite3,subprocess,pathlib
service='xuanjun-customer-center.service'
subprocess.run(['/usr/bin/systemctl','is-active','--quiet',service],check=True)
p=pathlib.Path('/var/lib/xuanjun-customer-center/center.sqlite')
if not p.is_file() or p.resolve()!=p:raise SystemExit(31)
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=2)
db.execute('pragma query_only=on')
db.execute('begin')
names={r[0] for r in db.execute("select name from sqlite_master where type in ('table','view')")}
if not {'projects','members','accounts'}<=names:raise SystemExit(32)
for n in names:
 cols=[x[1] for x in db.execute('pragma table_info("'+n.replace('"','""')+'")')]
 if re.search(r'membership|subscription|entitlement|paid_until|paid_through|renewal|subscriber|billing|plan_id|plan_end|workspace_id',' '.join([n]+cols),re.I):
  raise SystemExit(33)
db.close()
PY
