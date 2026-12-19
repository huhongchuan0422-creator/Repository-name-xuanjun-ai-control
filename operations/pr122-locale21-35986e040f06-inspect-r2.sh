#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import json,os,hashlib,re,subprocess
base='/delivery/previews/geo-growth/v7-e3a91b74/'
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
active=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
d={}
for name in ('','index.html','app.js','readability.css','ecosystem.css','styles.css'):
 u=base+name
 loc=re.findall(r'location\s+=\s+'+re.escape(u)+r'\s*\{(.{0,700}?)\n\s*\}',active,re.S)
 f=Path('/var/www/wenwenwenyiyiyi.work/current/public')/(base[1:]+(name or 'index.html'))
 d[name or 'root']=[hashlib.sha256(f.read_bytes()).hexdigest()[:10] if f.is_file() else '-',len(loc),any('proxy_pass' in x for x in loc),any('static-security' in x for x in loc)]
fd=os.open('/tmp/pr122-locale21-35986e040f06-geo.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as out:out.write(json.dumps({'stage':'checked','state':'demo','current':hashlib.sha256(conf.read_bytes()).hexdigest(),'status':d})+'\n')
PY
