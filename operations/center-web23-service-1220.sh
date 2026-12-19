#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'web23-original'
def sha(b):return hashlib.sha256(b).hexdigest()
unit='xuanjun-customer-center.service'
def system(*args):
 subprocess.run(['systemctl',*args],timeout=11,check=True)
def put(p,b):
 st=(p if p.exists() else core).stat()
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
assert (stage/'profileui-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b''.join((stage/('grantpart-eea17f8c-%d.b64'%i)).read_bytes() for i in range(3))
assert sha(encoded)=='eea17f8c8fe157228f3f38b1d226e23dabd66ba7c135c07945306eb0f21941df'
data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
wanted={root/k:v for k,v in data.items()}
extra={core.parent/n for n in ('registration_benefits.py','center_registration.py')}
assert set(wanted)==extra|{core.parent/'pr122_customer_http.py'}
for p in extra:assert not os.path.lexists(p)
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
assert sha(raw)=="d297a4a2d289f52498caa19f4c5cb146416dfab089573921e2fc0d9247ca2dbc"
assert len(m['files'])==270 and set(old)==set(wanted)-extra
for p in extra:
 before,after,edits=wanted[p]
 assert before==sha(b'') and len(edits)==1 and edits[0][:2]==[0,0]
 a=edits[0][2].encode()
 assert sha(a)==after
 compile(a,str(p),'exec')
 new[p]=a
 m['files'].append(dict(path='scripts/'+p.name,size=len(a),sha256=after))
m['files'].sort(key=lambda v:v['path'])
for leaf in ['index.html','app.js','app.css']:
 p=ui/leaf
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
 with (stage/'web23-transaction.log').open('a') as f:
  f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
system('is-active','--quiet',timer)
for n in range(12):
 if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
 time.sleep(.25)
else:raise RuntimeError('delivery busy')
check(old)
assert {r["path"] for r in m["files"]}=={r["path"] for r in json.loads(raw)["files"]}|{str(p.relative_to(root)) for p in extra}
kit(backup,old)
log('READY')
def switch(files):
 system('stop',unit)
 for p,b in files.items():
  if p in wanted or p==mf:put(p,b)
 if files is old:
  for p in extra:
   if p.exists():
    assert p.read_bytes()==new[p]
    p.unlink()
 system('start',unit)
 time.sleep(.8)
 health(files)
 if files is new:
  result=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-w','%{http_code}','https://xuanjunai.xin/customer/center/api/benefits'],timeout=5)
  assert result[-3:] in (b'401',b'403') and 'error' in json.loads(result[:-3])
try:
 log('APPLY_WEB23')
 switch(new)
 log('CHECKED')
except BaseException:
 log('RECOVER')
 switch(old)
 log('RESTORED')
 raise
PY
