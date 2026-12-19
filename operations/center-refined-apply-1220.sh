#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'refined-original'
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
assert (stage/'auth-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
wanted={core:'3f597819b57488c991d4b952804533dda5b00023a689f8611466f76029f77e46',ui/'index.html':'388a3f5557a339105bbf7a8ed264608f6b63b135f6f02eeb1a930f0435ce72f5',ui/'app.css':'c679ddb3eebd783462a2176ade352142e8fa321f3e2064ebd01b98bf391da041',ui/'app.js':'4c782d5ff33d80bb1bb14b78e20b7c47dd696fdd095ccbb82c093dfaee070a59'}
import zlib,base64
encoded=b''.join((stage/('refined-%d.b64'%i)).read_bytes() for i in (0,1))
assert sha(encoded)=='e9ef4def1a278694a76eef936cc4427ee893ef520f82a76998e68bf4472a9192'
delta=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
assert set(delta)=={'index.html','app.css','app.js'}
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
 with (stage/'refined-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
assert subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive'
asset=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','7','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/assets/brand-300-77fb623bb791.webp'],timeout=8)
assert sha(asset)=='77fb623bb791a43ea3c42df381ac9611cfe67daab67c96136a23bb084cc6a832'
check(old)
kit(backup,old)
def switch(files):
 for p in (ui/'app.css',ui/'app.js',ui/'index.html',mf):put(p,files[p])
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
