#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'plain-original'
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
assert (stage/'linked-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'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'
assert sha(encoded)=='abe08ab526efa276edd72f5d64c0545c61d58e5f94e3d8a93f6d2f160d14b563'
data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
wanted={root/k:v for k,v in data.items()}
assert set(wanted)=={core,core.parent/'pr122_customer_http.py',ui/'index.html',ui/'app.js',ui/'app.css'}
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
assert len(m['files'])==270 and set(old)==set(wanted)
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
 with (stage/'plain-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
assert subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive'
check(old)
kit(backup,old)
log('READY')
def switch(files):
 system('stop',unit)
 for p,b in files.items():put(p,b)
 system('start',unit)
 time.sleep(.8)
 health(files)
try:
 log('APPLY_OTP6')
 switch(new)
 log('CHECKED')
except BaseException:
 log('RECOVER')
 switch(old)
 log('RESTORED')
 raise
PY
