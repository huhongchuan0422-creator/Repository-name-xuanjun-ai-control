#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'verify-original'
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
assert (stage/'refined-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
wanted={core:'3f597819b57488c991d4b952804533dda5b00023a689f8611466f76029f77e46',ui/'index.html':'a4b7578aa175a7babf10174bfda744488b1d0c59e38c4de8c9bbc45d405e9a85',ui/'app.css':'5d79d3621a8f1a9fce0722e127dddbb0b9e9e834de029725d97b371eb09ca588',ui/'app.js':'2e442d96dda7d012cf2235b23e50c4731dae18f9f8d15c264421ace31c72f77c'}
import zlib,base64
delta={'app.js':['e42a8c934714ada4044e4539ba397867e71d0ad4ac0ff1bfaad1b47a7e6aa9f9',json.loads(zlib.decompress(base64.b64decode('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')))]}
old={};new={}
for row in m['files']:
 p=root/row['path']
 assert p.resolve()==p and root in p.parents
 b=p.read_bytes()
 assert len(b)==row['size'] and sha(b)==row['sha256']
 if p in wanted:
  old[p]=b
  assert sha(b)==wanted[p]
  a=b
  if p.name in delta:
   digest,edits=delta[p.name]
   lines=b.decode().splitlines(True)
   for i,j,t in reversed(edits):lines[i:j]=[t]
   a=''.join(lines).encode()
   assert sha(a)==digest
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
 with (stage/'verify-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
assert subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive'
check(old)
kit(backup,old)
def switch(files):
 for p in (ui/'app.js',mf):put(p,files[p])
 health(files)
try:
 log('BRAND_APPLY')
 switch(new)
 log('CHECKED')
except BaseException:
 log('RECOVER')
 switch(old)
 log('RESTORED')
 raise
PY
