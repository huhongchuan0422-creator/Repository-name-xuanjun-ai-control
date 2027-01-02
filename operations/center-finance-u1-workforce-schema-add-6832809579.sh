#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import sqlite3,stat,pathlib,contextlib,hashlib,os
p=pathlib.Path('/var/lib/xuanjun-customer-center/center.sqlite')
if p.resolve()!=p or not stat.S_ISREG(p.lstat().st_mode):raise SystemExit(80)
manifest=pathlib.Path('/usr/local/lib/xuanjun-customer-center/CUSTOMER_MANIFEST.json')
if hashlib.sha256(manifest.read_bytes()).hexdigest()!='e072a31febe690087d05b76cdae08c60728245f4162fced089c90c865c6cc3c0':raise SystemExit(84)
st=p.stat()
if os.geteuid()==0 and st.st_uid:
 os.setgroups([])
 os.setgid(st.st_gid)
 os.setuid(st.st_uid)
if os.geteuid()!=st.st_uid:raise SystemExit(85)
with contextlib.closing(sqlite3.connect(p.as_uri()+'?mode=rw',uri=True,timeout=5,isolation_level=None)) as db:
 db.execute('PRAGMA foreign_keys=ON')
 db.execute('BEGIN IMMEDIATE')
 try:
  org=db.execute("SELECT pk FROM pragma_table_info('enterprise_orgs') WHERE name='id'").fetchone()
  if org!=(1,):raise SystemExit(86)
  if db.execute("SELECT 1 FROM sqlite_master WHERE name='enterprise_workforce'").fetchone():raise SystemExit(87)
  db.execute('CREATE TABLE enterprise_workforce(org TEXT PRIMARY KEY REFERENCES enterprise_orgs(id),revision INTEGER NOT NULL,directory BLOB NOT NULL)')
  cols=[(r[1],r[2],r[3],r[5]) for r in db.execute('PRAGMA table_info(enterprise_workforce)')]
  if cols!=[('org','TEXT',0,1),('revision','INTEGER',1,0),('directory','BLOB',1,0)]:raise SystemExit(88)
  if [r[2:5] for r in db.execute('PRAGMA foreign_key_list(enterprise_workforce)')]!=[('enterprise_orgs','org','id')]:raise SystemExit(89)
  if db.total_changes or db.execute('PRAGMA foreign_key_check(enterprise_workforce)').fetchone():raise SystemExit(90)
  db.execute('COMMIT')
 except BaseException:
  if db.in_transaction:db.execute('ROLLBACK')
  raise
PY
