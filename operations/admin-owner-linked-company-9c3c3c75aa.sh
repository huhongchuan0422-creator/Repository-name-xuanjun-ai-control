#!/bin/bash
set -eu
/usr/bin/python3.11 -IB - <<'PY'
from pathlib import Path
from contextlib import closing
import os,sqlite3,stat
p=Path('/var/lib/xuanjun-customer-center/center.sqlite')
start=p.lstat()
if p.resolve(strict=True)!=p or not stat.S_ISREG(start.st_mode):raise SystemExit(80)
with closing(sqlite3.connect(p.as_uri()+'?mode=ro',uri=True,timeout=4,isolation_level=None)) as db:
    db.execute('PRAGMA query_only=ON')
    db.execute('BEGIN')
    if db.execute('PRAGMA query_only').fetchone()!=(1,) or not os.path.samestat(start,p.lstat()):raise SystemExit(81)
    found=db.execute("SELECT v FROM settings WHERE k='shop_manager_v1'").fetchone()
    if not found:raise SystemExit(81)
    import json
    active=json.loads(found[0])
    owner=active.get('user_id')
    if not owner or active.get('active') is not True:raise SystemExit(82)
    if not db.execute("SELECT 1 FROM accounts WHERE id=? AND verified=1",(owner,)).fetchone():raise SystemExit(83)
    current=db.execute("SELECT v FROM settings WHERE k IN ('enterprise_manager_v1',?) ORDER BY k DESC LIMIT 1",('enterprise_manager_v1:'+owner,)).fetchone()
    if not current or current[0]!=owner:raise SystemExit(84)
    if not db.execute("SELECT 1 FROM audit WHERE event='POOL_ACCOUNT_UPDATED' AND actor=? LIMIT 1",(owner,)).fetchone():raise SystemExit(85)
    rows=db.execute("SELECT DISTINCT m.org,m.role FROM enterprise_members m JOIN enterprise_account_links l ON m.id=l.member JOIN enterprise_orgs o ON o.id=m.org WHERE m.enabled=1 AND l.account=?",(owner,)).fetchall()
    if not rows:raise SystemExit(86)
    if not any(row[1]=='admin' for row in rows):raise SystemExit(87)
    if len({row[0] for row in rows if row[1]=='admin'})!=1:raise SystemExit(88)
    if not os.path.samestat(start,p.lstat()):raise SystemExit(89)
    db.rollback()
PY
