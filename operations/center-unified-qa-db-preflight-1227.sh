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
db.execute("pragma query_only=on")
cols={r[1] for r in db.execute('pragma table_info(accounts)')}
if not {'id','email_idx','email_enc','salt','password','verified','epoch'}<=cols:raise SystemExit(31)
if not all(callable(getattr(c,k,None)) for k in ('idx','encrypt','password','login','logout','tx','audit')):raise SystemExit(32)
for i in ('01','02'):
 address='center-unified-qa'+i+'@qa.xuanjunai.xin'
 if db.execute("SELECT 1 FROM accounts WHERE email_idx=?",(c.idx(address),)).fetchone():raise SystemExit(33)
if not all(r[1] in ('id','email_idx','email_enc','salt','password','verified','epoch') or not r[3] or r[4]!=None for r in db.execute('pragma table_info(accounts)')):raise SystemExit(34)
PY