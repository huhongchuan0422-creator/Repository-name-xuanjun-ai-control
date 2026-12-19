#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,pwd,stat,subprocess,json,re,time,shutil
from pathlib import Path as P
out={'before':shutil.disk_usage('/var').free//1048576}
def inspect(tag,p,depth=1):
 if not p.is_dir() or p.resolve()!=p:return
 r=subprocess.run(['du','-x','-B1M','-d',str(depth),str(p)],capture_output=True,timeout=8)
 data=[]
 for line in r.stdout.decode(errors='ignore').splitlines():
  n,_,s=line.partition('\t')
  if not n.isdecimal() or int(n)<8 or s==str(p):continue
  x=P(s);name=x.name
  if not re.fullmatch('[a-zA-Z0-9_.-]{1,65}',name) or (tag.startswith('claw') and name not in 'cache _cacache _logs _npx tmp tools node_modules browser chromium firefox webkit pip npm workspace workspaces .cache .npm extensions memory .git media agents sessions bin pnpm'.split()):name='other'
  if tag.startswith('release') and not name.startswith('pr122-'):name='other'
  data.append([int(n),name,int((time.time()-x.stat().st_mtime)//86400)])
 for i in range(0,min(len(data),28),5):out[tag+str(i)]=sorted(data,reverse=True)[i:i+5]
for k,p in [('cache','/root/.cache'),('release','/var/lib/xj-cloud-release-intake'),('publish','/var/lib/xj-shanghai-publish'),('static','/var/www/wenwenwenyiyiyi.work/releases')]:
 inspect(k,P(p),2 if k in ['cache','publish'] else 1)
for i,p in enumerate([P('/root')]+list(P('/home').iterdir())):
 for k in ['npm','cache','tools']:
  inspect('claw'+str(i)+k,p/'.openclaw'/k,2)
out['fs']=subprocess.check_output(['stat','-f','-c','%T','/var']).decode().strip()
out['after']=shutil.disk_usage('/var').free//1048576
fd=os.open('/tmp/xj-sh-capacity-d3-1219.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(out,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
