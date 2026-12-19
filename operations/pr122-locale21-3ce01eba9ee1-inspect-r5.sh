#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,sys,hashlib
from pathlib import Path
p=Path('/tmp/pr122-locale21-3ce01eba9ee1-active4.jsonl')
if not p.is_file() or p.is_symlink() or p.stat().st_uid:sys.exit(20)
r=json.loads(p.read_bytes())
if r['state']=='verified':sys.exit(0)
s=r['status']
if s.get('step')=='check':
 for k,v in s.items():
    if k.startswith('/'):
        if isinstance(v,list) and v[0]==200 and v[1]==v[2]:sys.exit(31)
        if k.startswith('/assets/'):sys.exit(32)
        if k in ['/zh-cn/','/en/']:sys.exit(33)
        sys.exit(34)
sys.exit({'reload':21,'preserve':22,'me':23,'private':24}.get(s.get('step'),25))
PY
