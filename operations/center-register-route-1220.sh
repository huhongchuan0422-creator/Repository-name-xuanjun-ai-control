#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'registerhash-original'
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
assert (stage/'couponexpiry-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'eNp9jk9PgzAYxr8K1gOQMNbSUsoMGg/edjLxtO1Q2peBwUJKcTHbvrtMnF6Ml+f99+T3vEekoW+7j2VvSZIs1Di47g3sQoFxYJdjs5R9H78OaLVBhAvFS6IzhlWOaZoCxYqVOKei5BXmWrAMU0g1SVPNMBUyT0nCRJ5xySqiUYRohmVSYk6YIFUCeamqhMuScZ4JXBLGlcI812VGQApaSTapJIlWJKGKEIqizSZlWZQyEaFDY3R3iKXWT+/Tu+tmcGDABn4th1rV0uzBj+ByKu6PW7s1XlMFX3Ns4PDyvL4pirZT0jWdiWsLVWjBjdbcXb2/xwlYFIV/a2F/SbH+6TQhvInxDexaPQ3hH85wjvZM5xoFge+HM98boAXlHkdX/xf04P+0K7/t9o25As5fOjhpXTCvznNBu93u/AnYeZkK'
assert sha(encoded)=='20e9df1051eae2e6e5165380b42310c4646a639e503bf93c00e982ea541282e9'
data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
wanted={root/k:v for k,v in data.items()}
assert set(wanted)=={ui/'app.js'}
old={};new={}
for row in m['files']:
 p=root/row['path']
 assert p.resolve()==p and root in p.parents
 b=p.read_bytes()
 assert len(b)==row['size'] and sha(b)==row['sha256']
 if p in wanted:
  old[p]=b
  before,after,edits=wanted[p]
  assert sha(b)==before
  lines=b.decode().splitlines(True)
  for i,j,t in reversed(edits):lines[i:j]=[t]
  a=''.join(lines).encode()
  assert sha(a)==after
  if p.suffix=='.py':compile(a,str(p),'exec')
  new[p]=a
  row.update(size=len(a),sha256=sha(a))
assert set(old)==set(wanted)
for k in ('index.html','app.css'):
 old[ui/k]=new[ui/k]=(ui/k).read_bytes()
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
 with (stage/'registerhash-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
for n in range(12):
 if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
 time.sleep(.25)
else:raise RuntimeError('delivery busy')
check(old)
assert sha(old[ui/'app.js'])=='168c6b1d740c90355e30c4b0938b6f06d84703e5d155d4038a951248976a4f1d'
assert sha(new[ui/'app.js'])=='370a2b061481f2e9bcf26ab466780b146cc069db71ea83fa4a83a12dc123c113'
assert sha(old[ui/'index.html'])=='d712f6153dabab74c0a818f0790da3da02c76e4eb77a8f5d7c88742f0dba73e2'
assert sha(old[ui/'app.css'])=='80fcd274174e931766b0b1ef5047206ae7658271a2ceb4901617efef564c9eaf'
kit(backup,old)
log('READY')
def switch(files):
 for p in (ui/'app.js',mf):put(p,files[p])
 health(files)
try:
 log('APPLY_GUARD')
 switch(new)
 log('CHECKED')
except BaseException:
 log('RECOVER')
 switch(old)
 log('RESTORED')
 raise
PY
