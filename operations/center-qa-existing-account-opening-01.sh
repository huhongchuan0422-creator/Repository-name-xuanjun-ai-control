#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
runuser -u xuanjun-customer -- /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import hashlib,sys,sqlite3,time
from types import SimpleNamespace
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
if hashlib.sha256((app/'scripts/center_stored.py').read_bytes()).hexdigest()!='398e6a911c75edaa5ea5d4f955a79056848d90393bf22723e3c36491eb653663':raise SystemExit(31)
sys.path.insert(0,str(app))
from scripts import center_stored
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=rw',uri=True,timeout=10,isolation_level=None)
db.execute('PRAGMA foreign_keys=ON')
db.execute('BEGIN IMMEDIATE')
try:
 rows=db.execute("SELECT a.id FROM accounts a JOIN enterprise_account_links l ON a.id=l.account JOIN enterprise_members m ON m.id=l.member JOIN enterprise_orgs o ON m.org=o.id WHERE a.verified=1 AND m.enabled=1 AND m.role='admin' AND o.name=?",('玄钧客户端联调测试企业 01',)).fetchall()
 if len(rows)!=1 or hashlib.sha256(rows[0][0].encode()).hexdigest()!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba':raise SystemExit(32)
 c=SimpleNamespace(db=db,now=lambda:int(time.time()))
 center_stored.install(db)
 center_stored.open_verified_empty(c,rows[0][0])
 if not center_stored.read(c,rows[0][0]):raise SystemExit(33)
 db.commit()
finally:db.close()
PY