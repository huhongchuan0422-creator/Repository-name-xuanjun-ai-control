#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import base64,hashlib,io,json,os,re,stat,tempfile,urllib.request,zipfile
from pathlib import Path
os.umask(0o077)
base=Path('/usr/local/lib/xuanjun-customer-center')
pin='4f686a77f1433030d8506b6a68c46afd5274ebc96f5c9c150034e42b0c12e532'

def sha(data):
    return hashlib.sha256(data).hexdigest()
def read(path):
    if path.resolve()!=path or not path.is_file() or path.stat().st_size>5000000:
        raise SystemExit(92)
    return path.read_bytes()
def put(path,data):
    path.parent.mkdir(parents=True,exist_ok=True)
    with path.open('xb') as f:f.write(data)
    path.chmod(0o444)
def stage(root):
    manifest=base/'CUSTOMER_MANIFEST.json'
    raw=read(manifest)
    allow={r['path']:r['sha256'] for r in json.loads(raw)['files']
           if re.fullmatch(r'scripts/(?:[a-zA-Z_][a-zA-Z_0-9]*\.py|catalog-origin\.json)',r['path'])}
    needed={'pr122_customer_http','pr122_customer_core','enterprise_accounts','enterprise_services','workspace'}
    if any('scripts/'+n+'.py' not in allow for n in needed):raise SystemExit(93)
    for name,digest in allow.items():
        if name=='scripts/boot.py':continue
        data=read(base/name)
        if sha(data)!=digest:raise SystemExit(94)
        put(root/name,data)
    if not (root/'scripts/__init__.py').exists():put(root/'scripts/__init__.py',b'')
    if read(manifest)!=raw:raise SystemExit(95)
    try:
        endpoint='https://api.github.com/repos/huhongchuan0422-creator/xuanjun-cloud-builds/contents/integration/bid-center-rc7.3.zip?ref=50b76f63bda20da3a4cba4868cf911829d8361fa'
        req=urllib.request.Request(endpoint,headers={'Accept':'application/vnd.github+json','User-Agent':'bid-integration'})
        with urllib.request.urlopen(req,timeout=14) as response:
            data=base64.b64decode(json.loads(response.read(120000))['content'])
    except Exception:raise SystemExit(96)
    if sha(data)!=pin:raise SystemExit(97)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for name in z.namelist():
            if name in ('bid_center.py','bid_provider.py') or re.fullmatch(r'bid/[a-zA-Z_][a-zA-Z_0-9]*\.py',name):
                put(root/name,z.read(name))
    for name in ('bid_center.py','bid_provider.py','bid/customer_host.py'):
        if not (root/name).is_file():raise SystemExit(98)
    for name in ('scripts','bid'): (root/name).chmod(0o555)
    root.chmod(0o555)
with tempfile.TemporaryDirectory(prefix='bid-host-',dir='/run') as tmp:
    root=Path(tmp)
    stage(root)
    # Independent runner mounts this directory read-only and creates its own private database.
PY
