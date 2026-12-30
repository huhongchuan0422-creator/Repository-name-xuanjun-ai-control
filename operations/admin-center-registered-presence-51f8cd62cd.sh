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
    if not db.execute("SELECT 1 FROM settings WHERE k GLOB 'model-intake-grants:*' LIMIT 1").fetchone():raise SystemExit(82)
    if not db.execute("SELECT 1 FROM settings s JOIN accounts a ON a.id=s.v WHERE s.k='enterprise_manager_v1' AND a.verified=1").fetchone():raise SystemExit(83)
    row=db.execute("SELECT json_valid(g.v),json_type(g.v) FROM settings s JOIN settings g ON g.k='model-intake-grants:'||s.v WHERE s.k='enterprise_manager_v1'").fetchone()
    if not row:raise SystemExit(84)
    if row!=(1,'array'):raise SystemExit(85)
    count=db.execute("SELECT count(*) FROM settings s JOIN settings g ON g.k='model-intake-grants:'||s.v JOIN json_each(g.v) r WHERE s.k='enterprise_manager_v1' AND json_type(r.value,'$.active')='true' AND json_extract(r.value,'$.grant.owner')=s.v").fetchone()[0]
    if count==0:raise SystemExit(86)
    if count!=1:raise SystemExit(87)
    if not os.path.samestat(start,p.lstat()):raise SystemExit(88)
    db.rollback()
PY
