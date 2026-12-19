#!/bin/bash
set -eu
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import fcntl,os,json,time,stat,tempfile,hashlib,subprocess
from pathlib import Path as P
root=P('/usr/local/lib/xuanjun-customer-center')
stage=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')
mf=root/'CUSTOMER_MANIFEST.json'
backup=stage/'original'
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
 for _ in range(18):
  try:
   for leaf in ('index.html','app.js','app.css','api/me'):
    url='https://xuanjunai.xin/customer/center/'+('' if leaf=='index.html' else leaf)
    b=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','2','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-w','%{http_code}',url],timeout=3)
    if leaf=='api/me':
     assert b[-3:] in (b'401',b'403') and 'error' in json.loads(b[:-3])
    else:assert b[-3:]==b'200' and b[:-3]==files[ui/leaf]
   check(files)
   return
  except (AssertionError,subprocess.SubprocessError,ValueError):time.sleep(.35)
 raise RuntimeError('health')
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert root.resolve()==root and stage.resolve()==stage and stage.stat().st_uid==0 and not stage.stat().st_mode&0o077
raw=mf.read_bytes()
assert sha(raw)=='9edcc6c63b3f421b3230e29e18e69ed1773f49e9267b2cc60bb47bd28f532695'
m=json.loads(raw)
ui=root/'deploy/pr122-customer-center/ui'
core=root/'scripts/pr122_customer_core.py'
wanted={core:'3f597819b57488c991d4b952804533dda5b00023a689f8611466f76029f77e46',ui/'index.html':'388a3f5557a339105bbf7a8ed264608f6b63b135f6f02eeb1a930f0435ce72f5',ui/'app.css':'c679ddb3eebd783462a2176ade352142e8fa321f3e2064ebd01b98bf391da041',ui/'app.js':'4c782d5ff33d80bb1bb14b78e20b7c47dd696fdd095ccbb82c093dfaee070a59'}
old={};new={}
for row in m['files']:
 p=root/row['path']
 assert p.resolve()==p and root in p.parents
 b=p.read_bytes()
 assert len(b)==row['size'] and sha(b)==row['sha256']
 if p in wanted:
  old[p]=b
  f=stage/p.name
  assert f.resolve()==f and f.stat().st_uid==0
  a=f.read_bytes()
  assert sha(a)==wanted[p]
  new[p]=a
  row.update(size=len(a),sha256=sha(a))
assert len(m['files'])==270 and set(old)==set(wanted)
old[mf]=raw
new[mf]=(json.dumps(m,ensure_ascii=False,sort_keys=True,separators=(',',':'))+'\n').encode()
import pwd
d={}
for p,b in old.items():assert b==(backup/p.name).read_bytes()
for n in range(2):
 for layer in ('local','web'):
  for leaf in ('index.html','app.js','app.css','api/me'):
   local=layer=='local'
   u=('http' if local else 'https')+'://xuanjunai.xin/customer/center/'+('' if leaf=='index.html' else leaf)
   opt=['--unix-socket','/run/xuanjun-customer-api/http.sock','-H','X-Xuanjun-Client-IP: 127.0.0.1','-H','X-Forwarded-Proto: https'] if local else ['--resolve','xuanjunai.xin:443:127.0.0.1']
   out=subprocess.run(['/usr/bin/curl','--noproxy','*','--max-time','2','-s','-w','%{http_code}',*opt,u],stdout=subprocess.PIPE)
   b=out.stdout
   d[layer+str(n)+leaf]=[out.returncode,b[-3:].decode('ascii','ignore'),len(b)-3,b[:-3]==old.get(ui/leaf),b'"error"' in b]
d['core_loadable']=os.access(core,os.R_OK)
d['socket']=P('/run/xuanjun-customer-api/http.sock').is_socket()
fd=os.open('/tmp/xj-sh-capacity-auth8g-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY