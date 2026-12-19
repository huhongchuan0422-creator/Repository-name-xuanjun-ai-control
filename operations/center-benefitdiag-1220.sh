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
 backup=stage/'benefitui-original'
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
 assert (stage/'web23-transaction.log').read_text().split()[-1]=='CHECKED'
 m=json.loads(raw)
 ui=root/'deploy/pr122-customer-center/ui'
 core=root/'scripts/pr122_customer_core.py'
 import zlib,base64
 encoded=b''.join((stage/('benefitui-%d.b64'%i)).read_bytes() for i in range(1))
 assert sha(encoded)=='eacc4b09a13286e47d52fe1f1954e2258a31c08ac5c0ba77a1a1b2900e98d59f'
 data=json.loads(zlib.decompress(base64.b64decode(encoded,validate=True)))
 wanted={root/k:v for k,v in data.items()}
 assert set(wanted)=={ui/'index.html',ui/'app.js',ui/'app.css'}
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
 assert len(m['files'])==272 and set(old)==set(wanted)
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
  with (stage/'benefitui-transaction.log').open('a') as f:
   f.write(str(int(time.time()))+' '+msg+'\n');f.flush();os.fsync(f.fileno())
 system('is-active','--quiet',timer)
 for n in range(12):
  if subprocess.check_output(['systemctl','show','--property=ActiveState','--value','xuanjun-customer-delivery.service']).strip()==b'inactive':break
  time.sleep(.25)
 else:raise RuntimeError('delivery busy')
 check(old)
 d={"plan":True,"backup_absent":not backup.exists()}
except Exception as e:
 d={"plan":False,"line":traceback.extract_tb(e.__traceback__)[0].lineno+1,"reason":type(e).__name__}
d['rows']=len(json.loads(mf.read_bytes())['files'])
d['stageInputs']=(stage/'benefitui-0.b64').exists()
d['backup']=backup.exists()
for part in ['web23','benefitui']:
 f=stage/(part+'-transaction.log')
 d[part]=[x.split()[-1] for x in f.read_text().splitlines() if x.split()[-1] in ('READY','RECOVER','CHECKED','RESTORED')][-4:] if f.exists() else []

fd=os.open('/tmp/xj-sh-capacity-benefitdiag-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY