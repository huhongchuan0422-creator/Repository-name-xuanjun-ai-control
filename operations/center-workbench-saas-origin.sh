#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,zipfile,io
digest='9fc93cc923501a83bcfdd8deac1253d3fcf40caa6e3c12a9091495493400d22d'
p=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
if p.resolve()!=p or not p.is_file() or p.stat().st_size!=190639:raise SystemExit('ENTRY')
raw=p.read_bytes()
if hashlib.sha256(raw).hexdigest()!=digest:raise SystemExit('ZIP')
with zipfile.ZipFile(io.BytesIO(raw)) as z:code=z.read('workbench.py')
if hashlib.sha256(code).hexdigest()!='fdb3c0829cef34350fcdedbb3c8f09ff2404fb02573d2edc6f093bd683f1e0cc':raise SystemExit('TOOL')
ns={}
exec(compile(code,'workbench.py','exec'),ns)

import json,os
app=ns['APP']
parent=ns['PARENT']
stage=parent.parent/('workbench-'+digest[:16])
if stage.exists():raise SystemExit(11)
if not (parent/'state').exists():raise SystemExit(12)
if (parent/'state').read_bytes()!=b'ACTIVE':raise SystemExit(13)
if ns['sha']((app/ns['MF']).read_bytes())!=ns['check_parent']():raise SystemExit(14)
try: keys=ns['verify_tree'](app)
except Exception:raise SystemExit(15)
with zipfile.ZipFile(io.BytesIO(raw)) as z:delta=json.loads(z.read('delta.json'))
for i,k in enumerate(ns['FILES']):
 if k not in keys:raise SystemExit(20+i)
 if ns['sha']((app/k).read_bytes())!=delta['before'][k]:raise SystemExit(40+i)
for i,k in enumerate(ns['EXTRA']):
 if k=='scripts/community_center_saas.py':
  if k not in keys:raise SystemExit(68)
  if ns['sha']((app/k).read_bytes())!='853cf381aa6f3931d93f775618de830907a27ac5cbbf4a9330731fa83778c139':raise SystemExit(69)
 elif k in keys or os.path.lexists(app/k):raise SystemExit(60+i)
for i,(k,h) in enumerate(delta['preserve'].items()):
 if k not in keys:raise SystemExit(68)
  if ns['sha']((app/k).read_bytes())!=h:raise SystemExit(80+i)
try:ns['check_site'](False)
except Exception:raise SystemExit(90)
print('WORKBENCH_SOURCE_MATCH')
PY
