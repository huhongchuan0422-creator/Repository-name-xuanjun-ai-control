#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
"""Refresh the approved 15-question aggregate only. No session, database or provider I/O."""
import hashlib,json,os,stat,tempfile,time,io,zipfile
from pathlib import Path as P
NAME='geo-site-public-search.json'
OLD='1c7253555f583263f63dca3dc4d68098df6022d02c27c8225b5a214e1b60464c'
NEW='ed82b296a959f7c648e7b0caace9c76b9c541230eeb35288c14018079d8c72a1'
ZIP='c1e088ff44055d565ad7f8694118a69bcbc1e29081b1e0f91dd66aebf3076104'
def need(v):
 if not v:raise ValueError('HOLD')
def sha(b):return hashlib.sha256(b).hexdigest()
def read(p,digest=None):
 need(p.resolve()==p and not p.is_symlink())
 with p.open('rb') as f:
  st=os.fstat(f.fileno())
  need(stat.S_ISREG(st.st_mode) and st.st_nlink==1 and st.st_size<500000)
  data=f.read(500000)
 need(not digest or sha(data)==digest)
 return data
def candidate(path):
 with zipfile.ZipFile(io.BytesIO(read(path,ZIP))) as z:
  need(z.namelist()==[NAME] and z.getinfo(NAME).file_size==4415)
  data=z.read(NAME)
 need(sha(data)==NEW)
 return data
def same_scope(a,b):
 def ids(data):
  obj=json.loads(data)
  need(obj['host']=='xuanjunai.xin' and obj['kind']=='PUBLIC_SEARCH')
  rows=obj['rows']
  need(len(rows)==15 and len({x['id'] for x in rows})==15 and len({x['path'] for x in rows})==14)
  need(0<obj['before']['at']<obj['after']['at']<=int(time.time()))
  return [(x['id'],x['prompt'],x['path'],x['group']) for x in rows]
 need(ids(a)==ids(b) and json.loads(a)['after']['at']<json.loads(b)['before']['at'])
def put(p,data,attrs,expect):
 need(p.parent.resolve()==p.parent)
 fd,name=tempfile.mkstemp(dir=p.parent,prefix='.geo-report-')
 try:
  with os.fdopen(fd,'wb') as f:
   f.write(data);f.flush()
   if hasattr(os,'fchown'):os.fchown(fd,*attrs[:2]);os.fchmod(fd,attrs[2])
   os.fsync(fd)
  if expect:read(p,expect)
  else:need(not os.path.lexists(p))
  os.replace(name,p)
  if os.name=='posix':
   fd=os.open(p.parent,os.O_RDONLY)
   try:os.fsync(fd)
   finally:os.close(fd)
 finally:
  if os.path.lexists(name):os.unlink(name)
def run(action,live,backup,archive,attrs):
 current=read(live)
 need(sha(current) in (OLD,NEW))
 if action=='verify':
  need(sha(current)==NEW)
  same_scope(read(backup,OLD),current)
 elif action=='rollback':
  before=read(backup,OLD)
  if sha(current)==NEW:put(live,before,attrs,NEW)
  read(live,OLD)
 elif action=='apply':
  fresh=candidate(archive)
  if sha(current)==NEW:return run('verify',live,backup,archive,attrs)
  same_scope(current,fresh)
  if not backup.exists():put(backup,current,(0,0,0o600),None)
  read(backup,OLD)
  try:
   put(live,fresh,attrs,OLD);run('verify',live,backup,archive,attrs)
  except BaseException:
   if sha(read(live))==NEW:put(live,current,attrs,NEW)
   raise
 else:raise ValueError()
def operation(action):
 import fcntl,pwd
 os.umask(0o077)
 need(os.geteuid()==0)
 lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 parent=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
 need(parent.resolve()==parent and parent.stat().st_uid==0 and not parent.stat().st_mode&0o077)
 prefix=parent/'geo-site-v2-cf6b215bbc78de4c'
 if action!='rollback':
  need(json.loads(read(prefix/'transaction.json'))['phase']=='ACTIVE')
 live=P('/var/lib/xuanjun-customer-center')/NAME
 backup=parent/('geo-search-before-'+NEW[:16]+'.json')
 archive=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+ZIP+'.zip')
 attrs=(0,pwd.getpwnam('xuanjun-customer').pw_gid,0o640)
 def check():
  st=live.lstat()
  need((st.st_uid,st.st_gid,stat.S_IMODE(st.st_mode))==attrs)
 check()
 run(action,live,backup,archive,attrs)
 check()
 print('GEO_REPORT',action,'VERIFIED',flush=True)

try:operation('verify')
except Exception as exc:
 print('GEO_REPORT STOP',type(exc).__name__);raise SystemExit(1)
PY
