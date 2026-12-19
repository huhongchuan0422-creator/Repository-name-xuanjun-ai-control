#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'geotab-original'
def sha(b):return hashlib.sha256(b).hexdigest()
unit='xuanjun-customer-center.service'
def system(*args):
 subprocess.run(['systemctl',*args],timeout=11,check=True)
def put(p,b):
 st=p.stat()
 fd,tmp=tempfile.mkstemp(dir=p.parent)
 with os.fdopen(fd,'wb') as f:
  f.write(b);f.flush()
  os.fchown(fd,st.st_uid,st.st_gid);os.fchmod(fd,stat.S_IMODE(st.st_mode))
  os.fsync(fd)
 os.replace(tmp,p)
def check(files):
 for x,b in files.items():assert x.read_bytes()==b
 system('is-active','--quiet',unit)
def health(files):
 start=time.monotonic()
 for leaf in ('api/me','index.html','app.js','app.css'):
  url='https://xuanjunai.xin/customer/center/'+('' if leaf=='index.html' else leaf)
  while True:
   r=subprocess.run(['/usr/bin/curl','--noproxy','*','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-w','%{http_code}',url],stdout=subprocess.PIPE,timeout=9)
   b=r.stdout
   status=b[-3:]
   log('PROBE_'+leaf.replace('/','_')+'_'+str(r.returncode)+'_'+str(int(status) if status.isdigit() else 0))
   if not r.returncode and leaf=='api/me' and status in (b'401',b'403') and 'error' in json.loads(b[:-3]):break
   if not r.returncode and leaf!='api/me' and status==b'200' and b[:-3]==files[ui/leaf]:break
   if time.monotonic()-start>10:raise RuntimeError('health')
   time.sleep(.6)
 check(files)
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert root.resolve()==root and stage.resolve()==stage and stage.stat().st_uid==0 and not stage.stat().st_mode&0o077
raw=mf.read_bytes()
vault=stage/'geo-site-v2-cf6b215bbc78de4c'
txn=json.loads((vault/'transaction.json').read_bytes())
assert txn['phase']=='ACTIVE' and txn['plan']==sha((vault/'plan.json').read_bytes())
prior=json.loads((vault/'plan.json').read_bytes())
for item in prior.values():
 p=P(item['dst'])
 assert p.resolve()==p and sha(p.read_bytes())==item['new']
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zipfile,io
digest='05e1dbf0181d759ee0c68939a0e7b6b44153530aaf364c0a1f1884a9746cc4c8'
src=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert src.resolve()==src and src.stat().st_size<100000
data=src.read_bytes()
assert sha(data)==digest
z=zipfile.ZipFile(io.BytesIO(data))
before={"scripts/pr122_customer_http.py":"a342e50f6305d7f704b9bcd6aa75fda587828383b2e213d6b4b8fddd765c82f9","deploy/pr122-customer-center/ui/app.js":"2102e94fb6232d60c9cfa8451d9a667fd6b225898760f7847b24d259cfbd6d3e"}
after={"deploy/pr122-customer-center/ui/app.js":"5f24b721548b482da26ca22e9bb639b9698f8572ef7fd8181d6bd9ec1332fd35","scripts/pr122_customer_http.py":"4ceb96b0ddd92ba7df3d61857e26e3d91886bc308ed2fe04a996df44262068e0"}
assert set(z.namelist())==set(before)==set(after) and len(z.namelist())==2
wanted={root/k for k in before}
old={};new={}
for row in m['files']:
 p=root/row['path']
 assert p.resolve()==p and root in p.parents
 b=p.read_bytes()
 assert len(b)==row['size'] and sha(b)==row['sha256']
 if p in wanted:
  old[p]=b
  assert sha(b)==before[row['path']]
  a=z.read(row['path'])
  assert sha(a)==after[row['path']]
  if p.suffix=='.py':compile(a,str(p),'exec')
  new[p]=a
  row.update(size=len(a),sha256=sha(a))
assert set(old)==wanted and len(m['files'])==278
for name in ('index.html','app.css'):
 p=ui/name
 old[p]=new[p]=p.read_bytes()
old[mf]=raw
new[mf]=(json.dumps(m,ensure_ascii=False,sort_keys=True,separators=(',',':'))+'\n').encode()

def kit(dest,files):
 dest.mkdir(mode=0o700)
 for p,b in files.items():
  f=dest/p.name
  with f.open('xb') as o:
   o.write(b);o.flush();os.fsync(o.fileno())
  assert f.read_bytes()==b
timer='xuanjun-customer-delivery.timer'
def log(msg):
 with (stage/'geotab-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
system('is-active','--quiet','xuanjun-customer-geo.socket')
check(old)
assert not backup.exists()
kit(backup,old)
log('READY')
def switch(files):
 system('stop',unit)
 for p,b in files.items():
  if p in wanted or p==mf:put(p,b)
 system('start',unit)
 time.sleep(.8)
 health(files)
 system('is-active','--quiet','xuanjun-customer-geo.socket')
try:
 system('stop',timer)
 for n in range(28):
  if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
  time.sleep(.25)
 else:raise RuntimeError('delivery busy')
 log('APPLY_TAB')
 try:
  switch(new)
  log('CHECKED')
 except BaseException:
  log('RECOVER')
  switch(old)
  log('RESTORED')
  raise
finally:system('start',timer)
system('is-active','--quiet',timer)
PY