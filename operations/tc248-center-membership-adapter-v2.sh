#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
"""Read schema only. Verify whether the existing export_collab adapter fits."""
import pathlib,sqlite3,subprocess,re
unit='xuanjun-customer-center.service'
def pid():
 return int(subprocess.check_output(['/usr/bin/systemctl','show',unit,'-p','MainPID','--value']))
start=pid()
p=pathlib.Path('/var/lib/xuanjun-customer-center/center.sqlite')
if start<=1 or not p.is_file() or p.resolve()!=p:raise SystemExit(31)
db=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=2)
db.execute('PRAGMA query_only=ON')
db.execute('BEGIN')
tables={r[0] for r in db.execute("select name from sqlite_master where type in ('table','view')")}
if not {'projects','members','accounts'}<=tables:raise SystemExit(32)
def cols(name):return {r[0].lower() for r in db.execute("SELECT name FROM pragma_table_info(?)",(name,))}
need={'tenant','handle','verified','revoked','receipt','since','until'}
if 'collab_membership' in tables:
 result=0 if need<=cols('collab_membership') else 41
elif any(need<=cols(t) for t in tables):
 result=42
elif any(re.search('membership|subscription|entitlement|paid_until|paid_through|renewal|subscriber',' '.join([t]+sorted(cols(t))),re.I) for t in tables):
 result=43
else:
 result=44
if db.total_changes or start!=pid(): raise SystemExit(45)
db.close()
raise SystemExit(result)
PY
