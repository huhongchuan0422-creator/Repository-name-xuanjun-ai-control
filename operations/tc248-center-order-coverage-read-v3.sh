#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,pathlib,sqlite3,subprocess
service='xuanjun-customer-center.service'
def pid():
 return int(subprocess.check_output(['/usr/bin/systemctl','show',service,'-p','MainPID','--value']))
p=pid()
assert p>1
dbpath=pathlib.Path('/var/lib/xuanjun-customer-center/center.sqlite')
assert dbpath.is_file() and dbpath.resolve()==dbpath
db=sqlite3.connect(dbpath.as_uri()+'?mode=ro',uri=True,timeout=2)
db.execute('PRAGMA query_only=ON')
db.execute('BEGIN')
tables={r[0] for r in db.execute("select name from sqlite_master where type='table'")}
assert {'projects','settings','audit'}<=tables
assert not db.execute("select 1 from projects where active=1 limit 1").fetchone()
assert not db.execute("select 1 from audit where event='AUTHORITY_SYNC' limit 1").fetchone()
assert not db.execute("select 1 from settings where k='authority_revision' and cast(v as integer)>0").fetchone()
if 'identity_mappings' in tables:
 assert not db.execute("select 1 from identity_mappings where status='ACTIVE' limit 1").fetchone()
assert db.total_changes==0 and p==pid()
db.close()
PY
