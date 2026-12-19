#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'nickname1-original'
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
 for leaf in ('api/me','api/benefits','index.html','app.js','app.css'):
  url='https://xuanjunai.xin/customer/center/'+('' if leaf=='index.html' else leaf)
  while True:
   r=subprocess.run(['/usr/bin/curl','--noproxy','*','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-w','%{http_code}',url],stdout=subprocess.PIPE,timeout=9)
   b=r.stdout
   status=b[-3:]
   log('PROBE_'+leaf.replace('/','_')+'_'+str(r.returncode)+'_'+str(int(status) if status.isdigit() else 0))
   if not r.returncode and leaf.startswith('api/') and status in (b'401',b'403') and 'error' in json.loads(b[:-3]):break
   if not r.returncode and not leaf.startswith('api/') and status==b'200' and b[:-3]==files[ui/leaf]:break
   if time.monotonic()-start>10:raise RuntimeError('health')
   time.sleep(.6)
 check(files)
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert root.resolve()==root and stage.resolve()==stage and stage.stat().st_uid==0 and not stage.stat().st_mode&0o077
raw=mf.read_bytes()
assert (stage/'registerhash-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import io,zipfile
pins={"deploy/pr122-customer-center/ui/app.js":["370a2b061481f2e9bcf26ab466780b146cc069db71ea83fa4a83a12dc123c113","548fac7282f9df47c74ef33669d5e5b19635695a8d9a8c50f8cd7f208defca07"],"deploy/pr122-customer-center/ui/app.css":["80fcd274174e931766b0b1ef5047206ae7658271a2ceb4901617efef564c9eaf","da22d5f30a45dd3179bbe00b40d2b992ec2834fb661e4ae56562a8a86e206fe4"],"deploy/pr122-customer-center/ui/index.html":["d712f6153dabab74c0a818f0790da3da02c76e4eb77a8f5d7c88742f0dba73e2","65538bdf15050c8c51f80037fc48bb5533e6de710b41b0d5c4e827756c19f33e"],"scripts/pr122_customer_core.py":["fce6bb825035f88f47cb10b01a4c3cf0443f0f6b450ec920fab211e1705ad47e","d48f68a7eb9fd809abc7eaba26308ea1804f719df57d3d1e7609ddb56f854dab"],"scripts/pr122_customer_http.py":["4ceb96b0ddd92ba7df3d61857e26e3d91886bc308ed2fe04a996df44262068e0","b940291b807da7cfb738e63571f6463236bd25454cc860b91ef92396ba24623d"]}
sha_zip='8d7c82909b83ccdba13f05506290d9e6a7fc627ee172ed5ccf558cfb669cbfad'
archive=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+sha_zip+'.zip')
assert archive.resolve()==archive and archive.is_file() and archive.stat().st_size==49115
payload=archive.read_bytes()
assert sha(payload)==sha_zip
with zipfile.ZipFile(io.BytesIO(payload)) as z:
 assert sorted(z.namelist())==sorted(pins)
 wanted={root/n:z.read(n) for n in pins}
assert set(wanted)=={core,root/'scripts/pr122_customer_http.py',ui/'app.js',ui/'index.html',ui/'app.css'}
old={};new={}
for row in m['files']:
 p=root/row['path']
 assert p.resolve()==p and root in p.parents
 b=p.read_bytes()
 assert len(b)==row['size'] and sha(b)==row['sha256']
 if p in wanted:
  before,after=pins[row['path']]
  a=wanted[p]
  assert p not in old and sha(b)==before and sha(a)==after
  if p.suffix=='.py':compile(a,str(p),'exec')
  old[p]=b;new[p]=a
  row.update(size=len(a),sha256=after)
assert set(old)==set(wanted)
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
 with (stage/'nickname1-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
check(old)
kit(backup,old)
log('READY')
def switch(files):
 system('stop',unit)
 for p,b in files.items():put(p,b)
 system('start',unit)
 health(files)
try:
 system('stop',timer)
 for n in range(32):
  if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
  time.sleep(.25)
 else:raise RuntimeError('delivery busy')
 check(old)
 try:
  log('APPLY')
  switch(new)
  log('CHECKED')
 except BaseException:
  log('RECOVER')
  switch(old)
  log('RESTORED')
  raise
finally:
 system('start',timer)
 system('is-active','--quiet',timer)
PY