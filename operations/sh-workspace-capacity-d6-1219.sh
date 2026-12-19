#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,stat,shutil,hashlib,time,json,pwd,subprocess,re
p=P('/var/lib/xj-shanghai-publish/runner/pr122-first-five-x9y1i1e4/isolated-webroot')
r=P('/var/www/wenwenwenyiyiyi.work')
o={'before':shutil.disk_usage('/var').free//1048576}
def inv(q):
 files={};size=0
 for parent,ds,fs in os.walk(q,followlinks=False):
  for n in ds+fs:
   f=P(parent)/n
   if f.is_symlink():raise ValueError()
   if n in fs:
    if not stat.S_ISREG(f.lstat().st_mode):raise ValueError()
    h=hashlib.sha256()
    with f.open('rb') as a:
     for part in iter(lambda:a.read(262144),b''):h.update(part);size+=len(part)
    files[f.relative_to(q).as_posix()]=h.hexdigest()
 return len(files),size,hashlib.sha256(json.dumps(files,sort_keys=True).encode()).hexdigest()
if p.is_dir() and p.resolve()==p:
 for q in (p/'releases').glob('*/public'):
  if q.resolve()!=q: continue
  try:o['isolated']=inv(q)
  except ValueError:pass
 for n in ['pr122-first-five-be9b5c17-r4','pr122-website-domain-brand-20261212-01']:
  q=r/'releases'/n/'public'
  if q.is_dir() and q.resolve()==q:
   try:o[n]=inv(q)
   except ValueError:pass
for k in ['/tmp','/var/tmp','/root']:
 data=[]
 for q in P(k).iterdir():
  if q.is_symlink():continue
  if q.is_file() and q.stat().st_size>=20*1048576:
   label='other'
   if re.fullmatch(r'(?:pr122|xj-|openclaw|xuanjun|www|pip|node|nginx)[A-Za-z0-9._-]{1,85}',q.name):label=q.name
   data.append([label,q.suffix[:8] if q.suffix in ('.gz','.zip','.tar','.xz','.tgz','.zst') else '-',q.stat().st_size,int((time.time()-q.stat().st_mtime)//86400)])
 o[k]=sorted(data,key=lambda a:-a[2])[:6]
o['after']=shutil.disk_usage('/var').free//1048576
fd=os.open('/tmp/xj-sh-capacity-d6-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(o,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY