#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,io,json,os,stat,subprocess,tempfile,time,zipfile
from pathlib import Path

unit='xuanjun-customer-center.service'
app=Path('/usr/local/lib/xuanjun-customer-center')
manifest=app/'CUSTOMER_MANIFEST.json'
path=app/'scripts/pr122_customer_http.py'
owner=Path('/var/lib/xj-enterprise-wechat-intake/recipient/wallet-dd8285fa435f')
release=owner/'listener-binding-v2'
archive=Path('/srv/xj-shanghai-publish/registered-incoming/ops-dd8285fa435f0aedeba17b621ea3da995b55d72f29996790b7fc62797b5bcb78.zip')
sha=lambda b:hashlib.sha256(b).hexdigest()
def system(*args):
 subprocess.run(['/usr/bin/systemctl',*args],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30,check=True)
def mode(p):
 v=p.lstat()
 if not stat.S_ISREG(v.st_mode) or p.resolve()!=p or v.st_uid!=0:raise ValueError('PATH')
 return v.st_uid,v.st_gid,stat.S_IMODE(v.st_mode)
def write(path,data,m):
 fd,tmp=tempfile.mkstemp(prefix='.wallet-',dir=path.parent)
 try:
  with os.fdopen(fd,'wb') as f:
   os.fchown(f.fileno(),m[0],m[1]);os.fchmod(f.fileno(),m[2])
   f.write(data);f.flush();os.fsync(f.fileno())
  os.replace(tmp,path)
 finally:Path(tmp).unlink(missing_ok=True)
def health():
 for _ in range(15):
  try:
   system('is-active','--quiet',unit)
   code=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1',
      '-sS','-o','/dev/null','-w','%{http_code}','-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json',
      '--data','{"action":"me"}','https://xuanjunai.xin/customer/center/api/enterprise'],stderr=subprocess.DEVNULL,timeout=5)
   if code in (b'401',b'403'):return
  except (OSError,subprocess.SubprocessError):pass
  time.sleep(.4)
 raise ValueError('HEALTH')

with Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 if (owner/'state').read_bytes()!=b'ACTIVE' or os.path.lexists(release):raise SystemExit(90)
 old=path.read_bytes(); old_manifest=manifest.read_bytes()
 raw=archive.read_bytes()
 if sha(raw)!='dd8285fa435f0aedeba17b621ea3da995b55d72f29996790b7fc62797b5bcb78':raise SystemExit(91)
 with zipfile.ZipFile(io.BytesIO(raw)) as z:
  original=z.read('pr122_customer_http.py')
 saved=json.loads((owner/'listener-binding-v1/after.json').read_bytes())
 if sha(old_manifest)!=saved[str(manifest)] or sha(old)!=saved[str(path)]:raise SystemExit(93)
 anchor=b"        self.factory=factory;self.providers=providers;self.origin=origin;self.assets=Path(assets);self.source_identity=source_identity"
 insert=b"""        if self.deployment_profile==FULL and not callable(getattr(providers,'enterprise_wallet_topup',None)):
            import os
            directory=Path(os.environ.get('CREDENTIALS_DIRECTORY','/nonexistent'))
            if not (directory/'enterprise-wechat-wallet.json').is_file():
                directory=Path('/run/credentials/xuanjun-customer-center.service')
            if (directory/'enterprise-wechat-wallet.json').is_file():
                from scripts.enterprise_native_transport import load_enterprise_wallet
                providers=load_enterprise_wallet(directory,providers)
"""
 if original.count(anchor)!=1:raise SystemExit(94)
 new=original.replace(anchor,insert+anchor,1);compile(new,str(path),'exec')
 m=json.loads(old_manifest)
 rows=[row for row in m['files'] if row['path']=='scripts/pr122_customer_http.py']
 if len(rows)!=1 or rows[0]['sha256']!=sha(old):raise SystemExit(95)
 rows[0].update(sha256=sha(new),size=len(new))
 after=json.dumps(m,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
 original_mode=mode(path);manifest_mode=mode(manifest)
 health()
 release.mkdir(mode=0o700)
 write(release/'http.py',old,(0,0,0o600))
 write(release/'manifest.json',old_manifest,(0,0,0o600))
 write(release/'after.json',json.dumps({str(path):sha(new),str(manifest):sha(after)}).encode(),(0,0,0o600))
 try:
  system('stop',unit)
  write(path,new,original_mode);write(manifest,after,manifest_mode)
  system('start',unit)
  health()
  write(release/'state',b'ACTIVE',(0,0,0o600))
 except BaseException:
  try:
   system('stop',unit)
   write(path,old,original_mode);write(manifest,old_manifest,manifest_mode)
   system('start',unit)
   health()
   write(release/'state',b'ROLLED_BACK',(0,0,0o600))
  except BaseException:raise SystemExit(97)
  raise SystemExit(96)
PY
