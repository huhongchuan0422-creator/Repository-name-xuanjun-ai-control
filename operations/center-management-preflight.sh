#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import os,sys,subprocess,sqlite3,hashlib,stat,json,re,shutil,time,tempfile,zipfile,io
from pathlib import Path as P
SHA='27774883ee8cdda5eb480c1808d0fbee3d26e2969b1f8adedb992cd9996fac49'
CENTER='xuanjun-customer-center.service'
MAIL='xuanjun-customer-delivery.timer'
TIMER='xuanjun-customer-geo.socket'
UNIT='xuanjun-customer-geo.service'
MF='CUSTOMER_MANIFEST.json'
APP=P('/usr/local/lib/xuanjun-customer-center')
DB=P('/var/lib/xuanjun-customer-center/center.sqlite')
ROOT=P('/var/lib/xuanjun-saas-catalog')
PUB=ROOT/'public/catalog.json'
ZERO=ROOT/'history/0.json'
LOCK=ROOT/'publish.lock'
UI='deploy/pr122-customer-center/ui/'
MAN=APP/UI/'management'
DROP=P('/etc/systemd/system')/(CENTER+'.d')/'91-shop-write.conf'
V=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('management-'+SHA[:16])
ZIP=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+SHA+'.zip')
def require(ok,code):
 if not ok:raise RuntimeError(code)
def sha(raw):return hashlib.sha256(raw).hexdigest()
def encode(x):return json.dumps(x,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
def clean(p):
 require(p.resolve()==p and not p.is_symlink(),'PATH')
 return p
def payload(p):
 clean(p);require(p.is_file() and p.stat().st_size<1000000,'FILE')
 return p.read_bytes()
def manifest(base,raw,m):
 obj=json.loads(raw)
 rows={x['path']:x for x in obj['files']}
 require(len(rows)==len(obj['files']),'DUPLICATE')
 for k,v in {**m['before'],**m['preserve']}.items():
  require(rows[k]['sha256']==v,'PREIMAGE')
 for k,digest in m['after'].items():
  require(k in m['before'] or k not in rows,'EXISTS')
  rows[k]={'path':k,'size':len(payload(base/k)),'sha256':digest}
 for k,x in rows.items():
  require(not k.startswith('/') and '..' not in k,'MANIFEST_PATH')
  b=payload(base/k)
  require(sha(b)==x['sha256'] and len(b)==x['size'],'MANIFEST_CONTENT')
 obj['files']=[rows[k] for k in sorted(rows)]
 return encode(obj)
class Live:
 def system(self,*args,check=True):
  return subprocess.run(['systemctl',*args],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=25,check=check).stdout.strip()
 def status(self,u):
  return self.system('show','-p','ActiveState','--value',u,check=False)
 def service_snapshot(self,u):
  # Query one unit in one systemctl invocation. Missing PID fields are unknown.
  fields={b'ActiveState',b'MainPID',b'ControlPID'}
  raw=self.system('show','-p','ActiveState','-p','MainPID','-p','ControlPID',u)
  values={}
  for line in raw.splitlines():
   key,sep,value=line.partition(b'=')
   require(sep and key in fields and key not in values,'UNIT_STATUS_INVALID')
   values[key]=value
  require(set(values)==fields and all(re.fullmatch(b'0|[1-9][0-9]*',values[k]) for k in (b'MainPID',b'ControlPID')),'UNIT_STATUS_INVALID')
  return (values[b'ActiveState'],int(values[b'MainPID']),int(values[b'ControlPID']))
 def quiesce(self,u,reason):
  # Never reset a moving unit. In particular, a failed worker can still have
  # an ExecStopPost control process. Wait for both processes to finish.
  for _ in range(75):
   status=self.service_snapshot(u)
   if status==(b'inactive',0,0):return
   if status==(b'failed',0,0):
    # Re-read before reset to ensure a new start has not raced the first read.
    if self.service_snapshot(u)==status:
     self.system('reset-failed',u)
     if self.service_snapshot(u)==(b'inactive',0,0):return
   time.sleep(.2)
  raise RuntimeError(reason)
 def stop(self,geo):
  if geo:
   for u in (TIMER,UNIT):
    if self.status(u) not in (b'inactive',b'',b'failed'):self.system('stop',u)
   if self.system('is-enabled',TIMER,check=False)==b'enabled':self.system('disable',TIMER)
   if self.system('show','-p','LoadState','--value',UNIT,check=False)==b'loaded':
    self.quiesce(UNIT,'GEO_WORKER_BUSY')
  self.system('stop',MAIL)
  try:
   self.quiesce('xuanjun-customer-delivery.service','DELIVERY_BUSY')
  except Exception:
   # Only restore the timer if the old healthy service is still serving.
   if self.status(CENTER)==b'active':self.system('start',MAIL)
   raise
  self.system('stop',CENTER)
  self.quiesce(CENTER,'CENTER_BUSY')
 def health(self,target):
  for u in (CENTER,MAIL):require(self.status(u)==b'active','SERVICE')
  if target=='new':
   require(self.status(TIMER)==b'active','GEO_TIMER')
   for u in (UNIT,TIMER):
    require(self.system('show','-p','FragmentPath','--value',u)==os.fsencode(self.units/u),'GEO_PATH')
  else:require(self.status(TIMER)!=b'active' and self.status(UNIT)!=b'active','GEO_NOT_OFF')
  for leaf in ('api/me','api/benefits','app.js','index.html','app.css'):
   url='https://xuanjunai.xin/customer/center/'+('' if leaf=='index.html' else leaf)
   for _ in range(5):
    r=subprocess.run(['/usr/bin/curl','--noproxy','*','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-w','%{http_code}',url],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=6)
    if r.returncode==0:
     if leaf.startswith('api/') and r.stdout[-3:]==b'403':break
     if not leaf.startswith('api/') and r.stdout[-3:]==b'200' and r.stdout[:-3]==payload(self.app/'deploy/pr122-customer-center/ui'/leaf):break
    time.sleep(.5)
   else:raise RuntimeError('HTTPS')
 def attributes(self,p):
  st=p.stat();return [st.st_uid,st.st_gid,stat.S_IMODE(st.st_mode)]
 def write(self,dst,b,mode):
  fd,name=tempfile.mkstemp(dir=dst.parent)
  try:
   with os.fdopen(fd,'wb') as f:
    if mode:
     os.fchown(fd,*mode[:2]);os.fchmod(fd,mode[2])
    f.write(b);f.flush();os.fsync(fd)
   os.replace(name,dst)
   fd=os.open(dst.parent,os.O_RDONLY)
   try:os.fsync(fd)
   finally:os.close(fd)
  finally:
   if os.path.lexists(name):os.unlink(name)

live=Live()
live.app=APP
live.units=P('/etc/systemd/system')
def write(p,b,mode=(0,0,0o600)):live.write(p,b,mode)
def mark(state):write(V/'state',state.encode())
def snapshot(t):
 with sqlite3.connect(clean(DB).as_uri()+'?mode=ro',uri=True,timeout=4) as src,sqlite3.connect(t) as db:
  src.backup(db)
  require(db.execute('pragma quick_check').fetchone()==('ok',),'BACKUP_CHECK')
def health(new):
 live.health('new')
 if new:
  paths=live.system('show','-p','ReadWritePaths','--value',CENTER).decode().split()
  require(all(str(p) in paths for p in (LOCK,ZERO.parent,PUB.parent)) and str(ROOT) not in paths,'WRITE_SCOPE')
  pid=int(live.system('show','-p','MainPID','--value',CENTER))
  require(pid>1 and P('/proc',str(pid)).stat().st_uid==986,'SERVICE_USER')
  rights(pid)
  for leaf in ('management/','management/api/management'):
   r=subprocess.run(['/usr/bin/curl','--noproxy','*','--max-time','5','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-o','/dev/null','-w','%{http_code}','https://xuanjunai.xin/customer/center/'+leaf],capture_output=True)
   require(r.returncode==0 and r.stdout==b'403','ANONYMOUS')
def verify_tree(path):
 obj=json.loads(payload(path/MF))
 seen=set()
 for row in obj['files']:
  k=row['path']
  require(k not in seen and '..' not in k and not k.startswith('/'),'KEY')
  seen.add(k)
  raw=payload(path/k)
  require(len(raw)==row['size'] and sha(raw)==row['sha256'],'TREE')
 return seen
def rights(pid):
 # Probe actual mount table and effective service uid. No new orders or prices.
 import pwd
 user=pwd.getpwuid(986)
 program="""import os,sys
os.setgroups([])
os.setgid(int(sys.argv[1]))
os.setuid(986)
base='/var/lib/xuanjun-saas-catalog/'
if not all(os.access(base+k,os.W_OK) for k in ('publish.lock','history','public')):sys.exit(20)
if not all(os.access(base+k,os.R_OK) for k in ('history/0.json','public/catalog.json')):sys.exit(21)
if os.access(base,os.W_OK) or os.access(base+'history/0.json',os.W_OK):sys.exit(22)
"""
 r=subprocess.run(['nsenter','--mount=/proc/'+str(pid)+'/ns/mnt','--',sys.executable,'-IB','-c',program,str(user.pw_gid)],capture_output=True,timeout=12)
 require(r.returncode==0,'ACCESS_'+str(r.returncode))
def original():
 require(payload(PUB)==payload(ZERO)==payload(V/'new/scripts/catalog-origin.json'),'ORIGIN')
 require(not (ROOT/'history/1.json').exists(),'PRICE_ALREADY_SET')
def plan():
 raw=payload(ZIP)
 require(sha(raw)==SHA,'ZIP')
 free=shutil.disk_usage(V.parent).free
 require(free>DB.stat().st_size*3+32000000,'SPACE')
 require(not os.path.lexists(DROP) and not os.path.lexists(MAN),'EXISTS')
 old=V/'old';new=V/'new'
 old.mkdir();new.mkdir()
 keys=verify_tree(APP)
 with zipfile.ZipFile(io.BytesIO(raw)) as z:
  m=json.loads(z.read('delta.json'))
  require(set(z.namelist())==set(m['after'])|{'delta.json'},'ZIP_NAMES')
  for k in keys|{MF}:
   for d in (old,new):
    (d/k).parent.mkdir(parents=True,exist_ok=True)
    (d/k).write_bytes(payload(APP/k))
  for k,digest in m['after'].items():
   require(not k.startswith('/') and '..' not in k and k.startswith(('scripts/',UI)),'FILE_PATH')
   require(k in m['before'] or not os.path.lexists(APP/k),'UNTRACKED')
   b=z.read(k);require(sha(b)==digest,'HASH')
   if k.endswith('.py'):compile(b,k,'exec')
   (new/k).parent.mkdir(exist_ok=True,parents=True)
   (new/k).write_bytes(b)
 (new/MF).write_bytes(manifest(new,payload(old/MF),m))
 verify_tree(new)
 original()
 require(not clean(LOCK).exists() or (LOCK.is_file() and LOCK.stat().st_nlink==1),'LOCK')
 paths=[ROOT,ROOT/'history',ZERO,ROOT/'public',LOCK]
 attrs={str(k):metadata(k) for k in paths if clean(k).exists()}
 modes={}
 for k in list(m['after'])+[MF]:
  ref=APP/k if k in m['before'] or k==MF else APP/(UI+'app.js' if k.startswith(UI) else 'scripts/pr122_customer_core.py')
  modes[k]=live.attributes(ref)
 write(V/'plan',encode(dict(m=m,attrs=attrs,modes=modes,old=sha(payload(old/MF)),new=sha(payload(new/MF)))))
 snapshot(V/'check.sqlite')
 schema(V/'check.sqlite',new)
 (V/'check.sqlite').unlink()
 mark('PREPARED')
def schema(dbpath,tree):
 sys.path.insert(0,str(tree))
 from scripts import shop_management as shop
 require(P(shop.__file__).resolve()==tree/'scripts/shop_management.py','SOURCE')
 with sqlite3.connect(dbpath,timeout=4) as db:
  db.execute('BEGIN IMMEDIATE')
  require(shop.crm._config(db) is not None,'REGISTRATION_POLICY')
  shop.install(db)
  require(db.execute('SELECT count(*) FROM shop_price_history').fetchone()==(0,),'PRICE_HISTORY')
  require(shop.shop_prices._store(ROOT)._origin()['revision']==0,'HISTORY')
  print('MANAGER_RECORD_PRESENT',int(bool(db.execute('SELECT 1 FROM settings WHERE k=?',(shop.SETTING,)).fetchone())),flush=True)
def metadata(p):
 import errno
 try:acl=os.getxattr(p,'system.posix_acl_access').hex()
 except OSError as e:
  if e.errno!=errno.ENODATA:raise
  acl=''
 return [*live.attributes(p),acl]
def grant(p,bits):
 import struct
 uid,gid,mode,acl=metadata(p)
 require(uid!=986 and not mode&0o022 and not acl,'ACL_EXISTING_'+p.name)
 if bits&2 and p.name=='history':os.chmod(p,mode|stat.S_ISVTX)
 group=mode>>3&7
 entries=[(1,mode>>6&7,0xffffffff),(2,bits,986),(4,group,0xffffffff),(16,group|bits,0xffffffff),(32,mode&7,0xffffffff)]
 os.setxattr(p,'system.posix_acl_access',struct.pack('<I',2)+b''.join(struct.pack('<HHI',*r) for r in entries))
def permissions(plan,new):
 import errno
 attrs=plan['attrs']
 if new:
  require(all(metadata(clean(P(k)))==v for k,v in attrs.items()),'ACL_CHANGED')
  if str(LOCK) not in attrs:LOCK.touch(0o600,exist_ok=False)
  for p,bits in ((ZERO,4),(ZERO.parent,7),(PUB.parent,7),(LOCK,6)):
   grant(p,bits)
  write(DROP,('[Service]'+chr(10)+'ReadWritePaths='+(' '.join(map(str,[LOCK,ZERO.parent,PUB.parent])))+chr(10)).encode(),(0,0,0o644))
 else:
  DROP.unlink(missing_ok=True)
  for k,attr in attrs.items():
   p=clean(P(k))
   if p==ROOT:continue
   require(live.attributes(p)[:2]==attr[:2],'OWNER_CHANGED')
   if attr[3]:os.setxattr(p,'system.posix_acl_access',bytes.fromhex(attr[3]))
   else:
    try:os.removexattr(p,'system.posix_acl_access')
    except OSError as e:
     if e.errno!=errno.ENODATA:raise
   os.chmod(p,attr[2])
  if str(LOCK) not in attrs and LOCK.exists():
   require(clean(LOCK).stat().st_size==0,'LOCK_CHANGED')
   LOCK.unlink()
def install(plan,target):
 new=target=='new'
 tree=V/target
 require(sha(payload(tree/MF))==plan[target],'PIN')
 verify_tree(tree)
 if new:MAN.mkdir(mode=0o755);os.chmod(MAN,0o755)
 for k in sorted(plan['modes'],key=lambda k:k==MF):
  path=clean(APP/k)
  if (tree/k).exists():write(path,payload(tree/k),plan['modes'][k])
  else:path.unlink(missing_ok=True)
 if not new and MAN.exists():MAN.rmdir()
 verify_tree(APP)
def start(new):
 live.system('daemon-reload')
 live.system('start',CENTER)
 live.system('start',MAIL)
 health(new)
def restore(plan):
 mark('RESTORING')
 live.stop(False)
 install(plan,'old')
 permissions(plan,False)
 start(False)
 mark('ROLLED_BACK')
def run(action):
 import fcntl,pwd
 os.umask(0o077)
 require(os.geteuid()==0 and pwd.getpwnam('xuanjun-customer').pw_uid==986,'IDENTITY')
 lock=clean(P('/var/lib/xuanjun-pr122-site-hub/transaction.lock')).open('rb')
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 clean(V)
 if action=='preflight' and not V.exists():
  health(False)
  V.mkdir(mode=0o700)
  try:plan()
  except Exception:
   if not (V/'state').exists():shutil.rmtree(V)
   raise
 require(V.is_dir() and V.stat().st_uid==0 and not V.stat().st_mode&0o077,'VAULT')
 phase=payload(V/'state').decode()
 p=json.loads(payload(V/'plan'))
 if phase in ('PREPARED','ROLLED_BACK','ACTIVE'):
  require(sha(payload(APP/MF))==p['new' if phase=='ACTIVE' else 'old'],'DRIFT')
  verify_tree(APP)
 if action=='activate' and phase=='PREPARED':
  health(False)
  original()
  require(all(metadata(clean(P(k)))==v for k,v in p['attrs'].items()),'ACL_CHANGED')
  require(DROP.parent.is_dir() and clean(DROP.parent).stat().st_uid==0,'DROPIN_PARENT')
  require(not os.path.lexists(DROP) and not os.path.lexists(MAN),'EXISTS')
  mark('SWITCHING')
  try:
   live.stop(False)
   snapshot(V/'center-before.sqlite')
   schema(DB,V/'new')
   permissions(p,True)
   install(p,'new')
   start(True)
   mark('ACTIVE')
  except Exception:
   restore(p)
   raise
 elif action=='rollback' and phase in ('SWITCHING','RESTORING','ACTIVE'):
  restore(p)
 elif action=='verify' or action=='activate':
  require(phase=='ACTIVE','NOT_ACTIVE')
  health(True)
  require(payload(ZERO)==payload(V/'new/scripts/catalog-origin.json'),'HISTORY')
 elif action=='preflight':
  require(phase=='PREPARED','STATE')
 elif action=='rollback':require(phase=='ROLLED_BACK','STATE')
 else:raise RuntimeError('ACTION')
 print('MANAGEMENT',action,payload(V/'state').decode(),sha(payload(APP/MF)))

run('preflight')
PY
