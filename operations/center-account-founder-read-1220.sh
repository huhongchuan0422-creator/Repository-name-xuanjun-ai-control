#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'founder-original'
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
assert (stage/'plain-transaction.log').read_text().split()[-1]=='CHECKED'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
import zlib,base64
encoded=b'eNqlVV1u3DYQvoqqFpAEyIqoXWlFG2pRJJs2QIoUdpA+rBcLihyt5ciiQlJrb428F+gReoDeIedp7tGhJP8nfSmhBUTNzDffDIffXruaq7oz+lmnSJJseK+NvAC1OTOmi7q9e7hyWT6PRRYvqmqRp5BQGqdxXiWkLAWnwCAt45KUMRWEV3FaMkpFjliJYBlULMvc0M2qOCOQlNU85guW8HhB4wp4PJ+LWY5fSAopiWclmZUxIzSZzygtCRcsF2WKPzdcrWY0xMc9bU9bAZWzYZzLvjUbbZjptc+hNaDCvhZh15dNzYPD09bB9a3zotZdw/aObJt95PzYNE6n5Dlw47BWOB3bX2Csw3pzJlX9OzO1bB1E3WtHg9qBOtC1gGhEU/KyGFNFoozgCnhvwD91T5avl8/fOjvn5fGbXzDOmLrdaue3n5fHS+d94QGXeq8NXGwqZC2wwzvinbpBVIHhZ7IFPxgT1JXNMXG3y6j9vZ1dW8VaU5xr2UaNZEL7GLCK18GdF1xx6Izjv2NND0ulpArf7rvp7Rg5K41FDtvgEbgC06vWGXt4Z0JavkEIf0geOLV2RD11EKudPhfFtYcNs+Be6PXYvk0t8I1xU+/A+/gwlV02/g53dRu9HlLU7ZjhsbEoyJehJscp39pivFU93LfdsEIQHJbH5Y91r56eF/pbpGkKHjbJXYcrkichyWeh63xlTTEamipS0DV7P4nj8D/G+PqW6qHdeg89vUPv3fL41ctXyxfexyCYSNA8JJR+nQQeo+xADTNeFN4FeIf/m9d0mZDRdDFuPvi2v6HHz1jbQoN21nXWuMPrpHQ0IQcT+/U6dAXml/tRiw5utOhghH3W188swLm2opRRoJzP8zwTlLA8pgkDSsmiTCtBWJxzRlhJs1lJ6RyFq2JzznNB0kU8yyqSchSllCfzlM9SlpMqJ/EcVYvHKDtVmdFFJcoqLRcZYEwyp5BzSsoFSXgpskWaEJYtrCgRGiZx6FZ9ywfZ4A0wdQLajqkfXOszeflynB+/Yo2G4Og739P2AtZm7wURHkZbDBZrOMNyD7Yg0XBWC4EmgyNnLdNpPDXY5m7hoGNaX0ol0EGBvY/BUSO3dfsGJW/C51pVhecd6ZHdiZGKbQHdL+QOXuGk+97V+cZ6ecHRUMev4zn6A2krj3fpbylj0ve6YxyeUkMCsn9MGSXgtln3u7OrdV02EFzjBeOy1cZpWAlN8aD2Dz2o/Qk0SEoq34tQD+qqBqz6CMOGgMc+K8EMO5ju8NoLfpgK9oeQurpJXBQDvyH/RKBkYguFkLy3/w8RV8AMLBuwOzxEo2S7HTOPrpFNhb2PpmyFR7x7VgNX5rnESUbt9j7/8dfnv//859On0WOkjtMNrfAH9wEXm4XPZd0KeRkxIZY7DH5doyy12DKvw/PD3oIX+kHx/dNZsxhWFRIS4uM6X5jGyWEWJla5sB1bCz3IwzdFsavh8qfbD8GoFJbYfSQRPdHKm2Yejff6478+wcSM'
assert sha(encoded)=='ef854be5024251a6db62394174d59982f24a621f118bec191c2064e052f81b19'
data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
wanted={root/k:v for k,v in data.items()}
assert set(wanted)=={core.parent/'pr122_customer_http.py',ui/'app.js'}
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
for leaf,expected in [('index.html','23a33fe8b9e249de86301a484999e7520ec9edfe64b8cb751f5c8e8ddbea7be5'),('app.css','4c39d5305768acb97df0bc1ae736abf8c65fdad85c96a41a931b2b84322e1f9b')]:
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
 with (stage/'founder-transaction.log').open('a') as f:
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
