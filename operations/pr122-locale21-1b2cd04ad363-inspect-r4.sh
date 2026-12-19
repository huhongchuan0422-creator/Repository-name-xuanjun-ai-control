#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,sys
from pathlib import Path
n='pr122-locale21-1b2cd04ad363'
p=Path('/var/lib/xj-cloud-release-intake')/n
s=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_bytes()
after=s==(p/'after2').read_bytes()
if not after and s!=(p/'before').read_bytes():sys.exit(42)
f=Path('/tmp/'+n+'-active4.jsonl')
if not f.is_file() or f.is_symlink():
 import shutil
 if shutil.disk_usage(p).free < 128*1048576:sys.exit(44)
 mb=int(Path('/proc/meminfo').read_text().split('MemAvailable:')[1].split()[0])/1024
 if mb<60:sys.exit(45 if after else 46)
 sys.exit(40 if after else 41)
d=json.loads(f.read_bytes())
if after and d['state']=='verified':sys.exit(0)
st=d['status']
if st.get('step')=='check':
 for k,v in st.items():
    if k.startswith('/'):
        if isinstance(v,list) and v[0]==200 and v[1]==v[2]:sys.exit(31)
        if k.startswith('/assets/'):sys.exit(32)
        if k in ['/zh-cn/','/en/']:sys.exit(33)
        sys.exit(34)
sys.exit({'reload':21,'preserve':22,'me':23,'private':24,'check':26}.get(st.get('step'),25))
PY
