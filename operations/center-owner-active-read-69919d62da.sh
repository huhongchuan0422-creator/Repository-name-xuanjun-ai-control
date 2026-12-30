#!/bin/bash
set -eu
/usr/sbin/runuser -u xuanjun-customer -- /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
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
    import json,hashlib,time
    m=Path('/usr/local/lib/xuanjun-customer-center/CUSTOMER_MANIFEST.json')
    if hashlib.sha256(m.read_bytes()).hexdigest()!='abd1e7ab0cf3b7c94b280426744d6b6350d062ee326c5031c10761a6fef12d6d':raise SystemExit(86)
    import sys
    from types import SimpleNamespace
    sys.path.insert(0,str(m.parent))
    from scripts import shop_management,enterprise_accounts,quota_pool
    db.row_factory=sqlite3.Row
    center=SimpleNamespace(db=db,now=lambda:int(time.time()),clock=time.time)
    row=db.execute("SELECT v FROM settings WHERE k=?",(shop_management.SETTING,)).fetchone()
    if not row:raise SystemExit(87)
    rec=json.loads(row[0])
    uid=rec.get('user_id')
    if rec.get('active') is not True:raise SystemExit(88)
    if not shop_management.manager(center,uid):raise SystemExit(89)
    if not enterprise_accounts.authorized(center,uid):raise SystemExit(90)
    if not quota_pool._draft_owner(center,uid):raise SystemExit(91)
    seen=False
    for k,v in db.execute("SELECT k,v FROM settings WHERE k GLOB 'model-owner-test-v1:*'"):
        rec=json.loads(v)
        if rec.get('owner')!=uid or rec.get('active') is not True:continue
        if rec.get('choice')!='f942c08a88f5982db688c9a1b683b5a3f4f7301053266313c45758746566f624':continue
        seen=True
        ref=k.split(':',1)[1]
        item=db.execute("SELECT entry FROM model_pool WHERE id=? AND rev=?",(ref,rec.get('revision'))).fetchone()
        if item:
            data=json.loads(item[0])
            if data.get('enabled') is True and data.get('kind')=='api' and data.get('vendor','').lower()=='openai' and (data.get('validUntil') is None or data['validUntil']>time.time()):
                if quota_pool.personal_test_current(center,uid,ref,rec["revision"]):break
    else:raise SystemExit(85 if seen else 84)
    print('CURRENT_OWNER_API_BOUND')
PY
