#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
import pwd,traceback
try:
 root=P('/usr/local/lib/xuanjun-customer-center')
 stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
 mf=root/'CUSTOMER_MANIFEST.json'
 backup=stage/'masked-original'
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
 assert (stage/'home-direct-transaction.log').read_text().split()[-1]=='CHECKED'
 m=json.loads(raw)
 ui=root/'deploy/pr122-customer-center/ui'
 core=root/'scripts/pr122_customer_core.py'
 import zlib,base64
 encoded=b'eNp9VG1v2zYQ/is37YOkRFX1Gr9gajusHjZga4FuQD84hkGRx4SITAoU1cYY9t9HinLsJlgFWT7f8Z577rmT/wkGqkVvhte9zotiT8fBqAPq/b0xfdofg/U2uOHZTY5Fy6uMLkhBs8Uq40izqmLl0nryGus8K9u8bDOSr4qqXK3anDKyZG1tP0ESVDQvWF0tOC95VtbLqqjLmpOivMkzssxrvly1q5wQtmr5CnnWMlJm9eKG57UtVS6CZLut8sTeAUMO+wMZHpDtCaVqlCaiKA3qZBQsXt9KsNeP8FF2RzD3CGS0T2kEJQYZ9FpIKnrShQOorxK+oBZc2ABhTOMwpPBBASdd1xL6AEad4IaxPQjjEDp1JyQYfDQJzATg9/eD/cEOQorBaGLEF4QBjRHyzpbRoCwFDVp9HVIPaM3Gs05Zm+Ij0tFgdBv8tflj88vfgAciuj1KmnhLsEf49dPHP08FB/j82+bTBgRr3sLPH94/tdHkt0ESWSGSOE45GnqvJEaxLyo4SGVcbcdpNrfZbtZs4oVm1NJqINE7jT5ehLlWB5g3Jn22MVRpBHHolTae/zlt1vapY6T62JvIV5/G5nyKYRSOhr9ahvE515KOHNXTfMTgRmhI29m+XB9TrWgOxz80s+VCcz2r3kXcVc135wKny54n8hjRe7DjPYFwhzJ5wp/ehHG8/jbvhVzu6hQlXcKU5SVPbNKh74SJwneXrT0g9k3hOuxQRlNa/KZZAHYDQpQ/D1Q+kF0g+Peg8Ue2awe4uw6vrq7Ca+965VzrnYNylkeYDsTXlsy1Z/li/h7XZXnrrCqRDOzApu0RTwcn2LMK+EixN7CZvoSSF6rZF3NykQ6YHWVHjsCIIXCwazSBWi/tlIWbdkQBaq30NM3WtvQArw+Y/s++3spgl2yrMrF3MO9OP7adoOkdWvHHwa6pYGHcNLaF9QsZv/O38s0++mPPVsEX2oZz8owV7hpvOG673b//ATwtu3E='
 assert sha(encoded)=='ac9717fdff7fbf05e897fc59d93fa6619b23c0d558385ef40556eb0b7fcd66aa'
 data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
 wanted={root/k:v for k,v in data.items()}
 assert set(wanted)=={core.parent/'pr122_customer_http.py'}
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
 for leaf,expected in [["index.html","0544cf83ec820b9f12a756b9d37b61e5b706642ae3a7fd3018f3561f61d76cf9"],["app.js","6c2acfe9a6b62a5d635da0af41c05d6f33b977cb5277ab96441f6d7c29749c84"],["app.css","5965c1785e39eca0c22a1cccd5c809cd721f53552c3e0c83690df4a4ccbb0b2c"]]:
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
  with (stage/'masked-transaction.log').open('a') as f:
   f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
 system('is-active','--quiet',timer)
 assert subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive'
 check(old)
 d={"plan":True,"backup_absent":not backup.exists()}
except Exception as e:
 d={"plan":False,"line":traceback.extract_tb(e.__traceback__)[0].lineno+1,"reason":type(e).__name__}
fd=os.open('/tmp/xj-sh-capacity-maskplan-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY