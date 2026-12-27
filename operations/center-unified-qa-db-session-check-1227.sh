#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
systemd-run --quiet --wait --pipe --collect --uid=xuanjun-customer --property=UMask=0077 --property=PrivateNetwork=yes --property=NoNewPrivileges=yes --property=ProtectSystem=strict --property=ReadWritePaths=/var/lib/xuanjun-customer-center --property=LoadCredential=runtime.json:/etc/xuanjun-customer-center/runtime.json /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sys,json,os,sqlite3,hashlib
from pathlib import Path
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts import pr122_customer_ops as ops
cfg=json.loads((Path(os.environ['CREDENTIALS_DIRECTORY'])/'runtime.json').read_bytes())
c=ops.factory(cfg,defer_delivery=True)
db=c.db
from contextlib import suppress
vault=Path('/var/lib/xuanjun-customer-center/qa-credentials')
users=[]
for i in ('01','02'):
 ref='center-unified-qa'+i
 p=vault/(ref+'.json')
 assert p.resolve()==p and p.stat().st_uid==os.getuid() and not p.stat().st_mode&0o077
 x=json.loads(p.read_bytes())
 row=db.execute('SELECT id,verified FROM accounts WHERE email_idx=?',(c.idx(x['email']),)).fetchone()
 if not row or row[0]!=x['id'] or row[1]!=1:raise SystemExit(61)
 users.append(x)
if len({x['id'] for x in users})!=2:raise SystemExit(62)
a,b=[c.login(x['email'],x['password']) for x in users]
try:
 if c.session(a['token'],a['csrf'])!=users[0]['id'] or c.session(b['token'],b['csrf'])!=users[1]['id']:raise SystemExit(63)
 c.logout(a['token'])
 try:c.session(a['token'])
 except Exception:pass
 else:raise SystemExit(64)
 if c.session(b['token'],b['csrf'])!=users[1]['id']:raise SystemExit(65)
finally:
 c.logout(b['token'])
PY