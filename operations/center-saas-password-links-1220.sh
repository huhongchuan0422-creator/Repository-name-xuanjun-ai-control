#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'ordersafe1-original'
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
assert (stage/'settings-tab1-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import base64,zlib
encoded=b'eNqdkm9LwzAQxr/KMV+0hTjcOt8IQ8aa4bB/tGsR2Ubp2msXzFJJ2unHN91Utoq+8MJBOO755Z5wy6U9GJA2e6AjxwISFHnymir1Vsk8UagUq4QyFfKCNCy3blZyJeAzLiDaokJIJQLb7Zo63XAELUQJEguUKDJUugBMXBacldsaioYXjPMdilr3ZLpZkXOmwL3W86pkAkqZilr1wT/UJO7ZXj8nNC/N6vYuqzeoBGQSc01kKYdsm4oS+6fMdvp+vunjO2ZNjabhUJdGFGZh4MGXR3i6oyGFRqFMWD6+NYipDRPL+ou06rUnfnAmGseZeFGwoBEchxtfdZkw8Z3DgAI5+EEEc/+U3oZpTAPPi/159JwsJpNF8hgHETVItxyEDg0N0pVDt28Wu7O563rUj35CvMCJXZq4wfTesI5eTl232VuTpT0cEns4Om7J2Vf8si7tpnyLRzaxR9f/Ea8/APRtz44='
assert sha(encoded)=='b46edf57d2055394e8178b6c78191a37edfd89afa7e03441607a1401013feb75'
edits=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
before=core.read_bytes()
assert sha(before)=='5672767dd6657878e6449784d3e923489436e8d6dae710130c4828e62397ecad'
lines=before.decode().splitlines(True)
for i,j,value in reversed(edits):lines[i:j]=[value]
wanted={core:''.join(lines).encode()}
pins={'scripts/pr122_customer_core.py':['5672767dd6657878e6449784d3e923489436e8d6dae710130c4828e62397ecad','dcd591615e16ed4fbe5869621f14ec4235fd5d9849c6256e45726410cc70c895']}
assert sha((root/'scripts/pr122_customer_http.py').read_bytes())=='da9f4b9079b89edc4a916ca39fb6dc97ae0039aeef665e645c15e43e29b93c68'
assert sha((ui/'app.js').read_bytes())=='9693141190449ebfe1e22ac5ae5974151ca559a6f2f9b9a186090ecff4acef48'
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
for n in ('index.html','app.css','app.js'):
 old[ui/n]=new[ui/n]=(ui/n).read_bytes()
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
 with (stage/'ordersafe1-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
check(old)
kit(backup,old)
log('READY')
def switch(files):
 system('stop',unit)
 for p,b in files.items():
  if p in wanted or p==mf:put(p,b)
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