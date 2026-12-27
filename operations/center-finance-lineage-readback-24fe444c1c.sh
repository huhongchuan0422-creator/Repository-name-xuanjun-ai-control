#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
from hashlib import sha256
import json,io,zipfile,sqlite3
from contextlib import closing
pin='7e2396a89ccef0fb757c1aef4526db5a0b193ed7b39059861f02344256db67a2'
app=Path('/usr/local/lib/xuanjun-customer-center')
state=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('admin-'+pin)
raw=(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')).read_bytes()
if sha256(raw).hexdigest()!=pin or (state/'pending').exists():raise SystemExit(121)
plan=json.loads((state/'plan').read_bytes())
if plan['pin']!=pin:raise SystemExit(122)
with zipfile.ZipFile(io.BytesIO(raw)) as z:
    ns={'switch_guard_version':1,'__name__':'backend'}
    exec(compile(z.read('backend.py'),'backend','exec'),ns)
    target=json.loads(z.read('backend.json'))['after']
web='deploy/pr122-customer-center/ui/management/'
assets={'app.js':'4ee9bf374318bdb677b58e6ed0f2bd8da7d9bf87a93e98104792b12bb4d00ce2',
        'app.css':'bfd90000e9cf46b351fa2890113a7f651691dd64fd387a2784af492067f44272',
        'index.html':'345540a75bfe4bc845ff63520b36e4266f48421a8887d4cbe2415583d890f81e'}
names=(*ns['REQUIRED'],*ns['OPTIONAL'],*(web+n for n in assets),'CUSTOMER_MANIFEST.json')
def digest(p):
    if p.resolve()!=p:raise SystemExit(123)
    return sha256(p.read_bytes()).hexdigest() if p.is_file() else None
for i,n in enumerate(names):
    if digest(app/n)!=plan['before'][n] or digest(state/('before-'+str(i)))!=plan['before'][n]:raise SystemExit(124)
flags=0
for n,v in target.items():
    if plan['after'][n]!=sha256(v.encode()).hexdigest():flags|=8 if n=='scripts/pr122_customer_http.py' else 16
for i,(n,v) in enumerate(assets.items()):
    if plan['after'][web+n]!=v:flags|=1<<i
def db():
    return sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True,timeout=3)
for downgrade in (False,True):
    try:ns['compatible'](db,downgrade)
    except Exception:flags|=64 if downgrade else 32
raise SystemExit(flags)
PY
