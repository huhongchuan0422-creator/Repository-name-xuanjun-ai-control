#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,re,json,hashlib
from pathlib import Path
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
items=[]
for m in re.finditer(r'location\s+=\s+/(?:en/)?downloads/\s*\{(?:[^{}]|\{[^{}]*\})*\}',conf):
    block=m[0]
    items.append(dict(url=block.split()[2],policy='static-security.conf' in block,methods='limit_except GET' in block,route='try_files' in block,usesmap='$xj_locale21_root' in block,headers=re.findall(r'add_header\s+([\w-]+)',block),format=hashlib.sha256(block.encode()).hexdigest(),directives=re.findall(r'(?:^|[;{}])\s*([a-z_]+)\s',block)))
fd=os.open('/tmp/pr122-locale21-download-ui-audit-1226.jsonl',os.O_EXCL|os.O_WRONLY|os.O_CREAT|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as out:
    os.fchmod(out.fileno(),0o644)
    print(json.dumps(dict(stage='checked',items=items,site=hashlib.sha256(conf.encode()).hexdigest())),file=out)
PY
