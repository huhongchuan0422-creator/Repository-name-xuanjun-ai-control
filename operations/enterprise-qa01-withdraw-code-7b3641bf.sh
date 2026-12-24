#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,io,json,os,stat,subprocess,tempfile,time,zipfile
from pathlib import Path

unit='xuanjun-customer-center.service'
app=Path('/usr/local/lib/xuanjun-customer-center')
manifest=app/'CUSTOMER_MANIFEST.json'
digest='7b3641bf4d8b91535bb372fd81bd845a84e40303f75dc43ac0ffa6371af97fa8'
owner=Path('/var/lib/xj-enterprise-wechat-intake/recipient/wallet-dd8285fa435f')
release=owner/'withdrawal-8027-disabled-7b3641bf4d8b'
archive=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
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
 if (owner/'state').read_bytes()!=b'ACTIVE' or os.path.lexists(release):raise SystemExit('RELEASE_STATE')
 for directory in (Path('/run/credentials/xuanjun-customer-center.service'),Path('/etc/xuanjun-customer-center'),Path('/etc/xuanjun-enterprise-api')):
  if os.path.lexists(directory/'enterprise-wechat-withdrawal.json'):raise SystemExit('WITHDRAWAL_POLICY_PRESENT')
 declared=subprocess.check_output(['/usr/bin/systemctl','show',unit,'-p','LoadCredential','--value'],timeout=5)
 if b'enterprise-wechat-withdrawal.json' in declared:raise SystemExit('WITHDRAWAL_POLICY_DECLARED')
 pid=subprocess.check_output(['/usr/bin/systemctl','show',unit,'-p','MainPID','--value'],timeout=5).strip()
 if not pid.isdigit() or int(pid)==0:raise SystemExit('CENTER_NOT_RUNNING')
 for entry in Path('/proc/'+pid.decode()+'/environ').read_bytes().split(b'\0'):
  if entry.startswith(b'CREDENTIALS_DIRECTORY='):
   directory=Path(os.fsdecode(entry.split(b'=',1)[1]))
   if os.path.lexists(directory/'enterprise-wechat-withdrawal.json'):raise SystemExit('WITHDRAWAL_POLICY_MOUNTED')
 raw=archive.read_bytes()
 if sha(raw)!=digest:raise SystemExit('ARCHIVE_DIGEST')
 old_manifest=manifest.read_bytes(); manifest_mode=mode(manifest)
 listing=json.loads(old_manifest)
 names={'pr122_customer_http.py','enterprise_ledger.py','enterprise_native_transport.py'}
 originals={}; updates={}
 with zipfile.ZipFile(io.BytesIO(raw)) as z:
  receipt=json.loads(z.read('receipt.json'))
  if set(z.namelist())!=names|{'receipt.json'} or set(receipt['before'])!=names or set(receipt['after'])!=names:
   raise SystemExit('RELEASE_SCOPE')
  for name in sorted(names):
   member='scripts/'+name
   target=app/member
   permissions=mode(target)
   previous=target.read_bytes()
   updated=z.read(name)
   rows=[r for r in listing['files'] if r['path']==member]
   if len(rows)!=1 or rows[0]['sha256']!=sha(previous) or receipt['before'][name]!=sha(previous):
    raise SystemExit('LIVE_SOURCE_CHANGED')
   if receipt['after'][name]!=sha(updated):raise SystemExit('SOURCE_DIGEST')
   compile(updated,name,'exec')
   rows[0].update(sha256=sha(updated),size=len(updated))
   originals[target]=(previous,permissions)
   updates[target]=(updated,permissions)
 after=json.dumps(listing,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
 health()
 release.mkdir(mode=0o700)
 for target,(previous,permissions) in originals.items():
  write(release/target.name,previous,(0,0,0o600))
 write(release/'manifest.json',old_manifest,(0,0,0o600))
 write(release/'after.json',json.dumps({**{str(p):sha(v[0]) for p,v in updates.items()},str(manifest):sha(after)}).encode(),(0,0,0o600))
 try:
  system('stop',unit)
  for target,(updated,permissions) in updates.items():write(target,updated,permissions)
  write(manifest,after,manifest_mode)
  system('start',unit)
  health()
  write(release/'state',b'ACTIVE_DISABLED',(0,0,0o600))
  print('ENTERPRISE_8027_CODE_ACTIVE_WITHOUT_POLICY',digest,flush=True)
 except BaseException:
  try:
   system('stop',unit)
   for target,(previous,permissions) in originals.items():write(target,previous,permissions)
   write(manifest,old_manifest,manifest_mode)
   system('start',unit)
   health()
   write(release/'state',b'ROLLED_BACK',(0,0,0o600))
  except BaseException:raise SystemExit('ROLLBACK_FAILED')
  raise SystemExit('ACTIVATION_ROLLED_BACK')
PY
