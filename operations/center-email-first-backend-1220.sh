#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'onepass-original'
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
assert (stage/'otpstatus-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'eNqVVNuKHDcQ/RUxeZgZaCa6ttRj5iFgBxaMEwj4ZbIMupR2m/R2dyTNOo3xv6d6brsYY+Oi+0GXOiWdc0qfF9mndiz5Vz88PR37tkyHJ9t2hwBd+wxp2ozTYrtfROZEDExorRslDMdPC+4d09x5K7zyEZqgPLXOKWlDQ5mmnnEWHFigsKgWXjlrTAAvtNJQB4+YPtqayZpHjyvUShccbXQTrNeCGeq0MkZE3tCoxaLa76VuKmlotSAYASJJ8NDmAmmVoYuVDSFBztVoc/40pLD7MPSw3v7dL+6rvTQcc8U5d47L7h3MF15dRus32XalGj/tZsTNGT/Z0g79Yeysh8ehC1jvWmL9ZmjPdeYq9/fVjdAxMc4P/pjL8ATp8FjKeCGzjngHB1xxqVkDTDqjg6La+hC4seCt5pzbQJGfugFRa+BWKAdSSiWNQTKtkTTUVMeojQLeNFRREzlzLvgGGVeOOoZcBuYjReKbJhg8Dg+2BuS8nslkoq7m/0bI19FGMoxwvvxut7xyvURCyXcC05ZXepakHwppe+KGMG1JbKELefd5eeJ8+eX7QGjBSMo0wmrO3r+A3q9Jm0/IqM2WJNtmIB9td4R3KQ1ptbz78PG393dvD7/fvXv/9q/l+gfa+CHBRRsvqJJKSw80OsasExbHNHhfQ91QwXQNUmsRzWzfBu3JakFZiEYFye2sTfRQO2e4okJFY6LU2CfUUWalFyiHlCLSWDuEBd9wGq3jjAE2jLJBajhpo2XFtPra6N8w4sn4Nze+kuYX8icaGtIzkPIIpIMH6yfE+fcIuSwzueaQZ9u14QRckR6w6VGvXGzXkbbk13i41KKCaUP+6LuJzBK64b/LtD8h4OREMhRiyTFb12Hd4QHlz+ATlM0L2txlu/Ns3pThH+gPbiqQV6xev+xC/W/HvCg+t9qWnJrzunRrxmpGfZWO4MfUn2pV36ol+GXzTz4laAJUR//wKSE/+Zacbfrlf6oxvPM='
assert sha(encoded)=='e4e5965111d8ab4cae5c6201ac96306d99c54198bb1daf97f9decc54127122dc'
data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
wanted={root/k:v for k,v in data.items()}
assert set(wanted)=={core,core.parent/'community_mail_delivery.py',core.parent/'pr122_customer_http.py'}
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
for leaf,expected in [('app.js','257de1d98cd4eb2110168af64a6815ca5e05452fa5b8a97b6c3044cbd3c58bdf'),('index.html','65c7204cfe42a5d12a3dff48913c91eafddd504cf702cd4241b62195eb50225e'),('app.css','ff94123440cb95b57bf6cacb99dbd0d2effcadc4819e91ef7a2f1757838e1b7a')]:
 p=ui/leaf
 assert sha(p.read_bytes())==expected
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
 with (stage/'onepass-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
assert subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive'
check(old)
kit(backup,old)
log('READY')
def switch(files):
 system('stop',unit)
 for p,b in files.items():
  if p in wanted or p==mf:put(p,b)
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
