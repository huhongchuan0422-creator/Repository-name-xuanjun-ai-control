#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,json,hashlib
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
rows={r['path']:r['sha256'] for r in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}
def load(n):
    k='scripts/'+n+'.py'
    path=app/k
    if path.resolve()!=path or not path.is_file():raise SystemExit(122)
    raw=path.read_bytes()
    if rows.get(k)!=hashlib.sha256(raw).hexdigest():raise SystemExit(123)
    return raw.decode('utf-8-sig').replace('\r\n','\n')
src=load('center_stored')
tree=ast.parse(src)
defs={n.name:n for n in tree.body if isinstance(n,ast.FunctionDef)}
mask=0
if hashlib.sha256(ast.get_source_segment(src,defs['read']).encode()).hexdigest()!='a1d13bde14b66e16d8566eed3710faef7c760eea02d9194f8f0b7f7cfc6b9dd6':mask|=1
imports={a.name for n in tree.body if isinstance(n,ast.ImportFrom) and n.module=='scripts.pr122_customer_core' for a in n.names if not a.asname}
if not {'Conflict','Denied','Unavailable'}<=imports:mask|=2
if not {'install','read','credit_wechat_topup','checkout_wechat_topup'}<=defs.keys():mask|=4
if 'chat-debit:' in src or 'center_stored_chat_billing' in src:mask|=8
offers={n.name:len(n.args.args) for n in ast.parse(load('enterprise_offer')).body if isinstance(n,ast.FunctionDef)}
if offers.get('hold')!=5 or offers.get('finish')!=4:mask|=16
if not {'scripts/workspace.py','scripts/account_capabilities.py'}<=rows.keys():mask|=32
raise SystemExit(mask)
PY
