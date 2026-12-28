#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,hashlib,stat,fcntl,json
from pathlib import Path
d=Path('/srv/xj-shanghai-publish/registered-incoming')
assert d.resolve()==d and d.stat().st_uid==988
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert hashlib.sha256(Path('/var/lib/xuanjun-project-publish/publish.py').read_bytes()).hexdigest()=='0c0f71bc0aa09d4454a7e96bccaff07ccc53257ee7c60b3badd37a2c4d101bff'
todo=[]
for site,sha in [('cn','767465c52e689f5e2c4d17135b15cebccc5e9f7e16891c181ee224796158ac1a'),('global','78855b1435951b01684d8f45df9bb59b5c7b72cde61b1f49b2ca8e629e884d19')]:
 project='furniture-v07-'+site
 release='v07-'+sha[:12]
 reg=json.loads((Path('/etc/xj-shanghai-registered-publish')/(project+'.json')).read_bytes())
 assert reg['releases'][release]['sha256']==sha and reg['project']==project
 src=d/('ops-'+sha+'.zip');dst=d/(project+'-'+release+'.zip')
 assert not os.path.lexists(dst) and src.resolve()==src and src.stat().st_nlink==1 and src.stat().st_uid==988 and stat.S_ISREG(src.stat().st_mode) and hashlib.sha256(src.read_bytes()).hexdigest()==sha
 todo.append((src,dst,sha))
done=[]
try:
 for src,dst,sha in todo:
  os.link(src,dst,follow_symlinks=False)
  try:
   assert src.samefile(dst) and hashlib.sha256(dst.read_bytes()).hexdigest()==sha
   src.unlink()
  except BaseException:
   dst.unlink();raise
  done.append((src,dst))
  assert dst.stat().st_nlink==1
except BaseException:
 for src,dst in reversed(done):
  if not os.path.lexists(src):dst.rename(src)
 raise
PY
