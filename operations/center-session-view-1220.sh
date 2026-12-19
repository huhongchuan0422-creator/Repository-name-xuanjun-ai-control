#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'sessionview-original'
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
assert (stage/'entryguard-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'eNqNVG1v21QU/itehGpbJI6TOG1eZKYxjUlIrNPaD0htNd34Hide3XvNvdetojTSmGB0U8uQNiZgQ2J8QAikdcBYN7bxZ8Dp+om/wLGdpM0QiC/2veeel+c852VQoBCFvF+ORKVaLXmxVHwDRMkDpkCU46BMosi6IgstbaVge1Xa6MzXqjXq1xvN+kKz4fsN0rGBELtSq9UrxG7QOgW706k4CzZp2nWbzju04VQcx5kvFLWC36wDdWqO15z3AUgDalWoNpq1Zr3h251qpbpQb3p2fQEocToVu+FQ0nQ8anc8v0KceYo+VlYqdlGrVNBbuawtsrCvBWyThAElCrTNALakpZ3RNkBK0gWNwSYIjcSqhzkFHupIjQutKwhTUiOa4CFYq2KVhaA04nk8ZurcJurKVKhEf5D+Z19cBlva24IT6hGpzvYIYxAaennCX3mLi3UZEQ/KFOS64lFJIpyAM938pzeLszFYF1KB+1YeUgt849SKHvIuj5Ve1D2M0wWqr1kB88IYPRuZvoWJE9MUoGLBppZvGPo4im5avYBSYHNzKJxCOyE+5UnhzzjwQiBiKcds5Jg1xpE/MPRXj79Lbh0c3nwyuvphcvBzcuuLZPfuXy92X+0fJDsHo7uPjh78evT1t6Nvnib7z5KXt5Mbe7nJH1evjfMfpt8hFsPrDbKzHzNPYSxtnKTBIzNnAVPJOAgYUvAaF5cjIiUmNMMJWo5NtbR6M1SftiIu1Xs526jpuu7E5+nJoTUl2jyJcIw5/RDZZ542hUyiAF0VO5z2izLoMhKaA48zqbQuMBAkVXLTvjw/vRbTflyMJo/HCQroBhJHD4/YtoHfz2QfxCDVZQESVHbP//+TjDYymLlPRwVrPRN6bo5Hp5CEDdAnxw6i9AMldVP1BN/S0l4/JwQXhp4X88/nHycvro7u/J5XdfTL98n13T+ffnr45fPk5edZkdt5/sIlWyRQmg9Io9EhEt5EogY5SUVPAE1nkoSypUuyASUugoyGDVA9Tlspo6f1i4tLy1iU8+eW9WIPCAUh85eBfpbjmmKqtNyPAFVwV4XphGNe5SuSp3y+Xzq7dOmd0jJfB6a30jYftgbDrFa5k3eXFi9YUomAdZFtI5WZrZhRpIABLXrE60FLZ7yEky1AH05So+PUhJVGMkwraxXDMHF6cw0Qwj3mbrUwuv/D6M6TZOdRcmv/1f71ZOfHw68+Gt3fS24+SG7vJb/dQeZWC2Yb7RAQUbF0J4d2Xgl8GWblfL2Gx32GBZztNPMYDT+JR8+HdDrFo3uPcXLzKT76ZA/Poxu3scxHD54d3nuYFzXzkUIKwVUihmNYXLSHKS5h8fV/i0itTLK9rWOI0U/XkI/k4e5o57OTnmeyzqW4lkT/jI9D4V6INzqQespkl0kq3N4W1rgtrC4oJPpS+ljKLJDPjDBj6tx1HbuS2py418z/GoPXR8bMduNFwa+ApwwfuxfMWSZO7LB2vlQ12s42R2FtbW34N9dx57o='
assert sha(encoded)=='41f8cf0602da262f65ae0ed003d831fec48d6efe328a939848c7f2667073e5d5'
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
 with (stage/'sessionview-transaction.log').open('a') as f:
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
