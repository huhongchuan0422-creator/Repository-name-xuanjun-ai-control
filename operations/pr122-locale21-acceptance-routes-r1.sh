#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import json,os,stat,hashlib,re
from pathlib import Path as P
p=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert p.resolve()==p and p.stat().st_uid==0
s=p.read_text()
items=[]
for l in s.splitlines():
    if not re.search('/(?:zh-cn/|en/)?customer/projects/acceptance',l):continue
    # Return only exact public rule shapes, no directory, credentials or variables from private config.
    x=re.search(r'(/(?:zh-cn/|en/)?customer/projects/acceptance(?:/index\.html|\.html|/)?)(?=[\s";])',l)
    if not x:continue
    items.append([x.group(1),'exact' if 'location =' in l else 'other', 'static' if 'try_files' in l else '308' if 'return 308' in l else '301' if 'return 301' in l else 'mapping',hashlib.sha256(l.encode()).hexdigest()[:20]])
assert len(items)<=25
out=P('/tmp/pr122-locale21-acceptance-routes-r1.jsonl')
with out.open('x') as f:f.write(json.dumps(dict(stage='checked',items=items),separators=(',',':'))+'\n')
os.chmod(out,0o644)
PY
