#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,stat,tempfile,json,hashlib,fcntl,subprocess,base64,zlib
from pathlib import Path as P
def need(ok):
 if not ok:raise RuntimeError('CHECK')
def h(b):return hashlib.sha256(b).hexdigest()
def read(p):
 need(p.resolve()==p and p.is_file())
 return p.read_bytes()
def write(p,b):
 fd,n=tempfile.mkstemp(dir=p.parent)
 try:
  with os.fdopen(fd,'wb') as f:
   if p.exists():
    st=p.stat()
    os.fchown(fd,st.st_uid,st.st_gid)
    os.fchmod(fd,stat.S_IMODE(st.st_mode))
    acl='system.posix_acl_access'
    if acl in os.listxattr(p):os.setxattr(fd,acl,os.getxattr(p,acl))
   f.write(b);f.flush();os.fsync(fd)
  os.replace(n,p)
  d=os.open(p.parent,os.O_RDONLY)
  try:os.fsync(d)
  finally:os.close(d)
 finally:
  if os.path.exists(n):os.unlink(n)
def site():
 for suffix,want in [('management/api/management','403'),('management/app.js','403'),('management/','303'),('','200')]:
  code=subprocess.check_output(['curl','--max-time','6','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-o','/dev/null','-w','%{http_code}','https://xuanjunai.xin/customer/center/'+suffix])
  need(code.decode()==want)
def main(action,before,after,delta):
 need(os.geteuid()==0)
 lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 root=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
 parent=root/'product-scope-fb5076855fb8cfe7'
 need(read(parent/'state')==b'ACTIVE')
 baseline=json.loads(read(parent/'plan'))['new']
 app=P('/usr/local/lib/xuanjun-customer-center')
 key='deploy/pr122-customer-center/ui/management/app.js'
 js=app/key;mf=app/'CUSTOMER_MANIFEST.json'
 v=root/('manager-guard-'+after[:16])
 state=v/'state'
 def pair(tag):
  a,b=read(v/(tag+'.js')),read(v/(tag+'.json'))
  need(h(a)==(before if tag=='old' else after))
  if tag=='old':need(h(b)==baseline)
  else:need(h(b)==read(v/'target').decode())
  return a,b
 def check(tag):
  need(pair(tag)==(read(js),read(mf)))
  site()
 def switch(tag):
  a,b=pair(tag)
  need(read(js) in (pair('new')[0],pair('old')[0]) and read(mf) in (pair('new')[1],pair('old')[1]))
  write(js,a);write(mf,b)
  check(tag)
  write(state,b'ACTIVE' if tag=='new' else b'ROLLED_BACK')
 if action=='preflight' and not v.exists():
  old=read(js);raw=read(mf)
  need(h(old)==before and h(raw)==baseline)
  obj=json.loads(raw)
  lines=old.decode().splitlines(True)
  for i,j,r in reversed(json.loads(zlib.decompress(base64.b64decode(delta)))):lines[i:j]=r
  new=''.join(lines).encode()
  need(h(new)==after)
  row,=[x for x in obj['files'] if x['path']==key]
  need(row['sha256']==before and row['size']==len(old))
  row.update(sha256=after,size=len(new))
  target=json.dumps(obj,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
  site()
  with tempfile.TemporaryDirectory(dir=root) as t:
   for name,data in [('old.js',old),('new.js',new),('old.json',raw),('new.json',target),('target',h(target).encode()),('state',b'PREPARED')]:write(P(t)/name,data)
   os.rename(t,v)
 need(v.resolve()==v and v.stat().st_uid==0 and not v.stat().st_mode&0o077)
 phase=read(state)
 if action=='activate' and phase==b'PREPARED':
  check('old');write(state,b'SWITCHING')
  try:switch('new')
  except Exception:
   switch('old')
   raise
 elif action=='rollback' and phase in (b'SWITCHING',b'ACTIVE',b'ROLLED_BACK'):switch('old')
 elif action=='preflight':
  need(phase==b'PREPARED');check('old')
 else:
  need(action in ('activate','verify') and phase==b'ACTIVE');check('new')
 print('GUARD',read(state).decode())

main('activate','865c229640da5398b1c773fe80c9844e69af78b20d019ddd1a0d15585b71db9a','bd47988d028ca46b19bbc70ca9e6c13e2fc4f8ea12ea3aa3272684d8f3ae2bc4','')
PY
