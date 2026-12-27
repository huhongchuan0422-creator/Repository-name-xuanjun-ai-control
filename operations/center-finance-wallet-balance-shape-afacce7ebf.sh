#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast,hashlib,json
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center')
key='scripts/center_stored.py'
file=app/key
if file.resolve()!=file:raise SystemExit(120)
raw=file.read_bytes()
if hashlib.sha256(raw).hexdigest()!={v['path']:v['sha256'] for v in json.loads((app/'CUSTOMER_MANIFEST.json').read_bytes())['files']}[key]:raise SystemExit(121)
fn=next(x for x in ast.parse(raw).body if isinstance(x,ast.FunctionDef) and x.name=='read')
body=ast.unparse(fn) if hasattr(ast,'unparse') else ast.get_source_segment(raw.decode('utf8'),fn)
simple=''.join(body.lower().split())
mask=0
if 'creditlimit' in simple or 'creditavailable' in simple:mask|=1
if 'availablebalance=total-held' not in simple:mask|=2
if 'sum(e.delta)' not in simple or 'sum(e.held_delta)' not in simple:mask|=4
if 'u.verified=1' not in simple:mask|=8
if 'held>total' not in simple:mask|=16
if 'a.uid=?' not in simple or 'joincenter_stored_entries' not in simple:mask|=32
if [p.arg for p in fn.args.args]!=['c','uid']:mask|=64
raise SystemExit(mask)
PY
