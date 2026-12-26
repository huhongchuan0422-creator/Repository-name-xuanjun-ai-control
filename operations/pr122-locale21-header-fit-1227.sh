#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,re,json,hashlib
from pathlib import Path
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
items=[]
for u in ['/assets/xuanjun-site-integration.css','/global-orbit/orbit-e799.js','/assets/public-controls-075ec163f497.css']:
 blocks=re.findall(r'location\s+=\s+'+re.escape(u)+r'\s*\{(?:[^{}]|\{[^{}]*\})*\}',conf)
 maps=re.findall(r'(?m)^\s*'+re.escape(u)+r'\s+(\S+);',conf)
 def src(s):
  m=re.search(r'public-deltas/([a-z0-9-]+)',s)
  return m[1] if m else ('var' if '$xj_locale21_root' in s else 'original')
 blk=blocks[0] if blocks else ''
 k=re.search(r'try_files\s+/([a-z0-9./-]+)\s+=404;',blk)
 f=Path('/var/www/wenwenwenyiyiyi.work/current/public')/u[1:]
 items.append([u,len(blocks),src(blk),[src(m) for m in maps],k[1] if k else '', 'static-security.conf' in blk,'limit_except GET' in blk, 'proxy_' in blk,hashlib.sha256(f.read_bytes()).hexdigest() if f.is_file() else None])
fd=os.open('/tmp/pr122-locale21-header-fit-1227.jsonl',os.O_EXCL|os.O_WRONLY|os.O_CREAT|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as out:
 os.fchmod(out.fileno(),0o644)
 print(json.dumps(dict(stage='checked',items=items)),file=out)
PY
