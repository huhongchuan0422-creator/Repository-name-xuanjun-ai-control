#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'couponexpiry-original'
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
assert (stage/'sessionview-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'eNqNVl9v3EQQ/yrOCWltznHsO/vunPYaldDyUspD4QHSCO2t93ILvvVpbSccyUkRL6RVSitRWiq1KikUAapogbYJLRFSvwrna/LEV2DWvv9KS04+eT0785uZ38yOvZ7zaMsP2nMtYRUKsyQOo6BJxSyhPKJiLmZzuNUyPglz80u5uutQzy7axC3VKcUVWizQQsUtuk6lbtYKVqHsuMR0ytTDds0yK7aHXZt4Zo3ULWyXvJyes0oVUqpZXtk2iWsWHYcWTWLXTLdYqZXqZsmr2GWzSB3PchzPNosV7DpWwa645RK26xZALC3ZZR2unFKjnNZZ9N4ap6LKY98/cVFc5Lllfalk6yVHz/k0GiidrgUi0vsPZz5rMdHWx+1TUy8gcRPyNrDnnVmFxTkWRqAkVLTKQlZjPovapIH5CkW6qlVPrUsrhdXVN1SECQliHiHNaDDPo3xjY2bcgSZoFAt+YmAx9JVpa8SnWLyVGYSqlulRP6RK2AjWhhurjK69I0PCEQu4HomYZrodbZR9SYcrp6SQ77MmDeJInUh9pFu29HJRz0H8fYVZQeuChg3II+DEZ+TTapophDxzRJba/0bXSX3hsM2JUo85kTuTOa2MLAQlDQou6xgy19ZfRdY4l8fJsmLqFQsYUdKOyOyUSLQzB4pSq+I1zCIFt9iQiBDpMfdgxamnk4BHIvB9KoyQrXDs9wukyOhmSCwERKdqE4Gle/2EtIEnBZDCSPHGHTbp8Vy91le6Od5wGxueEYdUfMy8mWp1ohWHwWTkXaBhCORD0/EgYoSq6ODxj8nV3WT39+Tqt8n2jX//2j54uJts7fZuPDrceXJ4517vu73k4Z/J/tfJpSuZ8j+bXyDtxFRMnf6if+9Ahtj32+sTNYvgLrTOoFauo7uye0fNAvl6VCwGcUsG2Q/+NVxkFPNgrfo2jqgBi8F5UlYE8wzSYL4HhkuF5QVD0GawSocKKezGBpFyzDjjK2cpP2WZ8jch/iCk4SlHiqhsNhqerKYKWUykDZyjxfMfIhgDq9hnnjoJqR0ll5jjG31kEEXtFg3qCoGK4ppPJXgtCIBFLh2cj5s1aBcWngWYiKp5TtcUmfsI402ZgqZl7KU0l3XXlTR30iGT5t1HB8SpoCYlZ+Vwm0Q+WQWWh32VFUBQHAa8Oo21gKCvXl7/qfd8R3GUlw+uo/kp8AXU3b91eO9Oppf8uo3mj/CW4iRbj3q376J5BP2Z9WR3/28Jfmen+/wpGjRik0aCERVB/3afPUu29pKrD3uXn/QufY90lHVxd+8KCMEU6VngebWfAHB9NPoCAsfKi10lM1Re3DcN00TaaO5YpqVbZlHSPDj4UJXqq8pjRMG5gGCfXoBw+YqKPm/MLp5H+ro8Ih8FnM6j0yHDcxfkK6iBGdIbQQyv7fl0XHa0Y6X74j7K1yk3Ql8edVOfLWh5ZIzLQAKsXPoZqqCg/FT58tMNC/xYC0jpPdiBMdG7vZlc+6q7twmPmcfe1rXk8l0p3L8lI/nht943W5I30BhQpfQPpo/D6IxP5aRflGfUgE8POPsqDzwYSmETZgck0Nv65eDLPyAyyWUeKcn2ze6zB72bTw9vPh5DnHgVVEMaDebN+DjR38VRw2gyrhYsu2xXiiX4spisyqzs7PGS2rr854ZTbXI8jRStgi7/U98pw6HcV1xe7vwHR9uZxQ=='
assert sha(encoded)=='079141e1ab2e2a831e9a9ed32efa31fb7e900b75f873af781046cfa8c2b79f5f'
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
 with (stage/'couponexpiry-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
for n in range(12):
 if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
 time.sleep(.25)
else:raise RuntimeError('delivery busy')
check(old)
assert sha(old[ui/'app.js'])=='f95ed434c96feea8e32e2893958f0b212759c057eda4b1084da94cd0bcf1a46d'
assert sha(new[ui/'app.js'])=='168c6b1d740c90355e30c4b0938b6f06d84703e5d155d4038a951248976a4f1d'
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
