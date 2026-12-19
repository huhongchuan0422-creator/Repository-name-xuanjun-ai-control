#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'entryguard-original'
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
assert (stage/'geohistory-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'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'
assert sha(encoded)=='2d3428078ff3fac5ccf3ed8da3ce26dc7413986061f66e6f0383185407423ed4'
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
assert len(m['files'])==278 and set(old)==set(wanted)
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
 with (stage/'entryguard-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
for n in range(12):
 if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
 time.sleep(.25)
else:raise RuntimeError('delivery busy')
check(old)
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
