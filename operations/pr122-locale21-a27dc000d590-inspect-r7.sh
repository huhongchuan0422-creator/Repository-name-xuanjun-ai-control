#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import re,hashlib,os,json,subprocess
from pathlib import Path
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
raw=conf.read_bytes()
active=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
res={}
for u in ['/delivery/','/delivery/cases.html','/task-center/','/zh-cn/customer/projects/acceptance/','/zh-cn/visual/','/en/visual/community-payment/','/zh-cn/marketplace/modules/','/visual/','/marketplace/modules/']:
 k=u.strip('/')+('/index.html' if u.endswith('/') else '')
 f=Path('/var/www/wenwenwenyiyiyi.work/current/public')/k
 assert 'preview' not in str(f)
 loc=re.findall(r'location\s+=\s+'+re.escape(u)+r'\s*\{(.{0,800}?)\n\s*\}',active,re.S)
 res[u]=[hashlib.sha256(f.read_bytes()).hexdigest()[:10] if f.is_file() else '-',len(loc),bool(re.search(r'location\s+=\s+'+re.escape(u)+r'\s*\{',active)),any('proxy_pass' in x for x in loc),any('static-security.conf' in x for x in loc)]
fd=os.open('/tmp/pr122-locale21-a27dc000d590-extras.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state='routes',current=hashlib.sha256(raw).hexdigest(),status=res))+'\n')
PY
