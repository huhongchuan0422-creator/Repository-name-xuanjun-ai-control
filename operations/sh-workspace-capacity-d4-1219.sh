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
parents=[P('/var/lib/xj-cloud-release-intake')/s for s in ["pr122-first-five-x7bigg0u","pr122-first-five-qzj3qfa0","pr122-first-five-hctqfd4m","pr122-first-five-_vc_vqjw","pr122-geo-robots-d8a28b1a-1weuxa_y","pr122-orbit21-e0ea8925-qiavcyqy","pr122-orbit21-e0ea8925-r2-p9hh07_m"]]+[P('/var/lib/xj-shanghai-publish/runner/pr122-first-five-x9y1i1e4')]
for i,p in enumerate(parents):
 if not p.is_dir() or p.resolve()!=p:continue
 out['structure'+str(i)]=[[t.name if re.fullmatch('[a-zA-Z0-9_.-]{1,64}',t.name) else 'other',t.lstat().st_size,t.lstat().st_uid] for t in list(p.iterdir())[:9]]
 inspect('job'+str(i)+'-',p,2)
 out['stats'+str(i)]=[sum(1 for t in p.rglob('*') if t.is_symlink()),sum(1 for t in p.rglob('*') if t.is_file())]
p=P('/var/www/wenwenwenyiyiyi.work')
out['current']=(p/'current').resolve().name
out['current-top']=[t.name for t in list((p/'current').iterdir())[:6]]
for i,p in enumerate(P('/home').iterdir()):
 for k in ['npm','tools','cache']:
  w=p/'.openclaw'/k
  if w.is_dir() and w.resolve()==w:inspect('installed'+str(i)+k,w,1)
out['after']=shutil.disk_usage('/var').free//1048576
fd=os.open('/tmp/xj-sh-capacity-d4-1219.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(out,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
