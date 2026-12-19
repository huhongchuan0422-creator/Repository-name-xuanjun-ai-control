#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import re,os,json,hashlib,subprocess,http.client,socket,ssl
from pathlib import Path
cfg=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,check=True).stdout.decode()
old='wenwenwenyiyiyi.work'
new='xuanjunai.xin'
a={}
for h in (old,new):
 entries=[]
 for name,text in re.findall(r'^# configuration file ([^:\n]+):\n(.*?)(?=^# configuration file |\Z)',cfg,re.M|re.S):
  for part in re.split(r'(?m)^\s*server\s*\{',text)[1:]:
   names=re.findall(r'(?m)^\s*server_name\s+([^;]+);',part)
   if not any(h in v.split() for v in names) or not re.search(r'listen\s+[^;]*443',part):continue
   f=Path(name)
   entries.append([f.name,hashlib.sha256(f.read_bytes()).hexdigest(),len(names[0].split()),f.is_symlink(),sum(1 for x in ['/','/about','/about/brand-platform'] if re.search(r'location\s+=\s+'+re.escape(x)+r'\s*\{',part))])
 stats=[]
 for u in ['/','/about','/about/brand-platform']:
  c=http.client.HTTPSConnection(h,context=ssl.create_default_context(),timeout=6)
  c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=6)
  try:
   c.request('GET',u);r=c.getresponse();stats.append([r.status,hashlib.sha256(r.read()).hexdigest()[:12]])
  except Exception as e:stats.append(type(e).__name__)
  finally:c.close()
 a['old' if h==old else 'new']=[entries,stats]
fd=os.open('/tmp/pr122-locale21-39e3af160a21-inspect.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o644)
with os.fdopen(fd,'w') as o:
 os.fchmod(fd,0o644)
 o.write(json.dumps(dict(stage='checked',state='inventory',status=a))+'\n')
PY
