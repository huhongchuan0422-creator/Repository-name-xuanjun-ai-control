#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,stat,hashlib,time,json,pwd,shutil,fcntl
from pathlib import Path as P
base=P('/var/lib/xj-cloud-release-intake')
original=P('/var/lib/xj-shanghai-publish/runner/pr122-first-five-x9y1i1e4/source.tar.gz')
receipt='/tmp/xj-sh-capacity-d5-1219.json'
assert base.resolve()==base and os.geteuid()==0 and not os.path.lexists(receipt)
lock=os.open('/run/xj-capacity-clean-1219.lock',os.O_NOFOLLOW|os.O_CREAT|os.O_WRONLY,0o600)
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def free():return shutil.disk_usage('/var').free//1048576
out={'before':free(),'removed':[],'kept':[]}
def validate(p,uid):
 st=p.lstat()
 assert p.resolve()==p and stat.S_ISREG(st.st_mode) and st.st_uid==uid and st.st_nlink==1 and st.st_size>200000000 and time.time()-st.st_mtime>43200
 h=hashlib.sha256()
 with p.open('rb') as f:
  assert os.path.samestat(st,os.fstat(f.fileno()))
  for chunk in iter(lambda:f.read(1048576),b''):h.update(chunk)
 assert p.lstat().st_mtime_ns==st.st_mtime_ns
 return (p,st,h.hexdigest())
def unused(item):
 path,st,digest=item
 for fd in P('/proc').glob('[0-9]*/fd/*'):
  try:
   if os.path.samestat(st,fd.stat()):return False
  except FileNotFoundError:pass
 s=path.lstat()
 return os.path.samestat(st,s) and st.st_nlink==1 and s.st_size==st.st_size and s.st_mtime_ns==st.st_mtime_ns
def process(paths,pin,label):
 try:
  arr=[validate(base/d/'source.tar.gz',0) for d in paths]
  if not pin:pin=arr[-1][2]
  if not all(x[2]==pin for x in arr):out[label]='mismatch';return
  keep=max(arr,key=lambda x:x[1].st_mtime_ns) if label=='first' else arr[-1]
  out['kept'].append([keep[0].parent.name,pin])
  for item in arr:
   if item==keep or not unused(item):continue
   assert os.path.samestat(keep[1],keep[0].lstat()) and keep[0].stat().st_mtime_ns==keep[1].st_mtime_ns
   assert item[0].parent.parent==base and item[0].parent.stat().st_uid==0
   item[0].unlink()
   out['removed'].append([item[0].parent.name,item[1].st_size])
  out[label]='verified'
 except (OSError,AssertionError) as e:out[label]=type(e).__name__
pin='0946f084cb3062d944d9641fe60a5e67d7b9faf8d87ce298b7ffac30161c8763'
try:
 if validate(original,988)[2]==pin:process(["pr122-first-five-x7bigg0u","pr122-first-five-qzj3qfa0","pr122-first-five-hctqfd4m","pr122-first-five-_vc_vqjw"],pin,'first')
except (OSError,AssertionError) as e:out['original']=type(e).__name__
process(["pr122-orbit21-e0ea8925-qiavcyqy","pr122-orbit21-e0ea8925-r2-p9hh07_m"],None,'orbit')
out['after']=free()
fd=os.open(receipt,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(out,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY