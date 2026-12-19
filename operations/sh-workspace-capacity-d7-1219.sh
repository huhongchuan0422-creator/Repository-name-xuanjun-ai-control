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
expected=(3271,328119598,'0b6a3cf62461dd0b84703e5294b66d5df62c17d3d1a0b796374a9b65da410229')
items=list((p/'releases').glob('*/public'))
assert len(items)==1
dest=items[0];master=r/'releases/pr122-first-five-be9b5c17-r4/public'
assert p.resolve()==p and dest.resolve()==dest and master.resolve()==master and master!=dest
assert dest.parent.parent==p/'releases' and dest.stat().st_uid==988 and time.time()-dest.stat().st_mtime>43200
assert (r/'current').resolve().name=='pr122-orbit21-e0ea8925-r2'
assert inv(master)==expected and inv(dest)==expected
assert all(t.lstat().st_uid==988 and t.lstat().st_dev==dest.stat().st_dev for t in dest.rglob('*'))
for entry in P('/proc').glob('[0-9]*'):
 for f in [entry/'cwd']+list(entry.glob('fd/*')):
  try:target=os.readlink(f)
  except OSError:continue
  assert not target.startswith(str(p)+'/')
assert shutil.rmtree.avoids_symlink_attacks
o['kept']=master.parent.name
o['sha']=expected[2]
o['isolated']=dest.parent.name if re.fullmatch('[a-zA-Z0-9_-]+',dest.parent.name) else 'isolated'
# Isolated build cache only. No website release or incoming archive is modified.
shutil.rmtree(dest)
o['cleared']=not dest.exists()
o['verified']=inv(master)==expected
o['after']=shutil.disk_usage('/var').free//1048576
fd=os.open('/tmp/xj-sh-capacity-d7-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(o,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY