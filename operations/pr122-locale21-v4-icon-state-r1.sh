#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,sys,json
from pathlib import Path as P
d=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/website-v4-199f3b42f2a5c20e')
a=P('/usr/local/lib/xuanjun-customer-center')
files=[P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf'),a/'deploy/pr122-customer-center/ui/index.html',a/'CUSTOMER_MANIFEST.json']
assert all(p.resolve()==p and p.is_file() for p in files)
pins=json.loads((d/'pinned').read_bytes())
flags=0
for i,key in enumerate(['before','html','manifest']):
 if hashlib.sha256(files[i].read_bytes()).hexdigest()!=pins[key]:flags+=1<<i
pid=int(P('/run/nginx.pid').read_text())
if not (pid>1 and P('/proc/%d/exe'%pid).resolve()==P('/usr/sbin/nginx').resolve()):flags+=8
if not P('/proc/%d/cmdline'%pid).read_bytes().startswith(b'nginx: master'):flags+=16
if (d/'status').exists():flags+=32
if not all(hashlib.sha256((d/k).read_bytes()).hexdigest()==v for k,v in pins.items()):flags+=64
print('WEBSITE_V4_DIAG',flags)
if flags:sys.exit(64+flags)
PY
