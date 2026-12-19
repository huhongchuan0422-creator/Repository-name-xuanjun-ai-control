#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import sqlite3,os,time,pwd,json
f=P('/var/lib/xuanjun-customer-center/center.sqlite')
assert f.is_file() and f.resolve()==f and f.stat().st_uid==pwd.getpwnam('xuanjun-customer').pw_uid
db=sqlite3.connect(f.as_uri()+'?mode=ro',uri=True,timeout=4)
try:
 db.execute('PRAGMA query_only=ON')
 db.execute('BEGIN')
 now=int(time.time())
 def count(sql,args=()):return int(db.execute(sql,args).fetchone()[0])
 d={'projects':count('select count(*) from projects'),'history':count('select count(*) from project_history'),
    'members':count('select count(*) from members where active=1'),
    'authority_imported':bool(count("select count(*) from settings where k='authority_revision' and cast(v as integer)>0")),
    'contract_owner_current':count("""select count(distinct p.id) from projects p join members m on m.project=p.id and m.user_id=p.owner and m.active=1 and m.role='OWNER'
    join accounts a on a.id=p.owner and a.verified=1 join project_history h on h.project=p.id and h.revision=p.revision
    where p.active=1 and p.expires>? and length(p.authority_ref)>0""",(now,)),
    'active_preparation_references':count("select count(*) from links where active=1 and channel='COMMUNITY_SAAS_ORDER'")}
finally:db.close()
fd=os.open('/tmp/xj-sh-capacity-projectaudit1220-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as stream:
 json.dump(d,stream);stream.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY