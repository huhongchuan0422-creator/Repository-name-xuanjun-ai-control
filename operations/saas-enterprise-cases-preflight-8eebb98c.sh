#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,tempfile,io,zipfile,stat,os,fcntl,subprocess,time
from pathlib import Path as P
job='preflight'
digest='8eebb98c556e5ec85c949099816e717ce5bb4343b39e16f527d307cbae95a795'
module='enterprise-cases'
sh=module=='enterprise-cases'
rollback=job=='rollback'
unit='xuanjun-customer-center.service' if sh else 'xuanjun-community-f-0130.service'
intake=P('/var/lib/xj-cloud-release-intake')
state=intake/('business-'+digest[:20])
def need(v,n):
 if not v:raise SystemExit(n)
def sha(b):return hashlib.sha256(b).hexdigest()
def safe(p):
 need(p.resolve()==p and p.is_file(),'PATH '+p.name)
 return p.read_bytes()
def put(p,b,ref=None):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(b);f.flush()
  if ref:
   t=ref.stat();os.fchown(f.fileno(),t.st_uid,t.st_gid);os.fchmod(f.fileno(),stat.S_IMODE(t.st_mode))
  os.fsync(f.fileno())
 os.replace(f.name,p)
def system(cmd):
 subprocess.run(['/usr/bin/systemctl',cmd,unit],check=True,timeout=60,stdout=subprocess.DEVNULL)
def health():
 for _ in range(20):
  try:
   system('is-active')
   if sh:
    status=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-o','/dev/null','-w','%{http_code}','-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','--data','{"action":"me"}','https://xuanjunai.xin/customer/center/api/enterprise'],timeout=5)
    if status not in (b'403',b'401'):raise ValueError()
   else:
    time.sleep(2);system('is-active')
   return
  except (ValueError,subprocess.SubprocessError):time.sleep(1)
 raise RuntimeError('HEALTH')
lock=(P('/var/lib/xuanjun-pr122-site-hub/transaction.lock') if sh else intake).resolve()
fd=os.open(lock,os.O_RDONLY)
fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
raw=safe(P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip') if sh else intake/'verified'/(digest+'.zip'))
need(sha(raw)==digest,'ARCHIVE')
z=zipfile.ZipFile(io.BytesIO(raw))
d=json.loads(z.read('patch.json'))
need(sorted(z.namelist())==sorted(['patch.json',*d['files']]) and module==d['module'],'SCOPE')
key=d['host']
need(all(P(k).name==k and k.endswith('.py') for k in [key,*d['files']]),'NAME')
if sh:
 scripts=P('/usr/local/lib/xuanjun-customer-center/scripts')
else:
 pid=subprocess.check_output(['/usr/bin/systemctl','show','-p','MainPID','--value',unit],timeout=6).decode().strip()
 proc=P('/proc')/pid
 args=(proc/'cmdline').read_bytes().decode().split('\0')
 roots=[(proc/'cwd').resolve(),*[P(x).parent for x in args if x.startswith('/') and x.endswith('.py')]]
 paths={p.resolve() for r in roots for p in (r/'scripts',r) if (p/key).is_file()}
 need(len(paths)==1,'F_HOST_COUNT')
 scripts=paths.pop()
need(scripts.resolve()==scripts and state.resolve()==state,'ROOT')
host=scripts/key
current=safe(host)
original=safe(state/key) if rollback else current
if module=='community-merchant':
 need(sha(original)=='29344f8d157966b71454ebe7b3bf3c2d9e00c916cab0db374a2aaf792e92afed','F_BASE')
if module=='merchant-onboarding':
 need(all(s in original for s in (b'APPLICANT',b'_ocr_origin',b'wechat_apply',b'wechat_status',b'source_origin=')),'F_APPLICATION_SOURCE')
sep=b'\r\n' if b'\r\n' in original else b'\n'
a,b=[d[k].encode().replace(b'\n',sep) for k in ('anchor','replacement')]
need(original.count(a)==1 and b not in original,'HOST_ANCHOR')
patched=original.replace(a,b)
need(patched.count(b)==1 and patched.replace(b,a)==original,'REVERSIBLE')
compile(patched,key,'exec')
need(current==(patched if rollback else original),'HOST_DRIFT')
extra={}
for k,h in d['files'].items():
 data=z.read(k);need(sha(data)==h,'SOURCE');compile(data,k,'exec')
 p=scripts/k
 need(safe(p)==data if rollback else not os.path.lexists(p),'EXTRA_DRIFT')
 extra[p]=data
before={host:current};after={host:original if rollback else patched}
if sh:
 mf=scripts.parent/'CUSTOMER_MANIFEST.json'
 before[mf]=safe(mf);listing=json.loads(before[mf])
 rows={i['path']:i for i in listing['files']}
 name='scripts/'+key
 need(len(rows)==len(listing['files']) and rows[name]['sha256']==sha(current),'MANIFEST')
 rows[name].update(sha256=sha(after[host]),size=len(after[host]))
 for p,v in extra.items():
  k='scripts/'+p.name
  if rollback:need(rows.pop(k)['sha256']==sha(v),'EXTRA')
  else:
   need(k not in rows,'MANIFEST_EXTRA')
   rows[k]=dict(path=k,size=len(v),sha256=sha(v))
 listing['files']=[rows[k] for k in sorted(rows)]
 after[mf]=json.dumps(listing,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
health()
print('VERIFIED',module,sha(original),sha(patched))
if job=='preflight':raise SystemExit(0)
need(job in ('activate','rollback'),'JOB')
if not rollback:
 state.mkdir(mode=0o700)
 for p,v in before.items():put(state/p.name,v)
else:need(safe(state/'status')==sha(current).encode(),'STATUS')
def replace(files,add):
 if add:
  for p,v in extra.items():put(p,v,host)
 for p,v in files.items():put(p,v,p)
 if not add:
  for p in extra:p.unlink(missing_ok=True)
modified=False
try:
 system('stop')
 need(all(safe(p)==v for p,v in before.items()),'DRIFT')
 need(all(safe(p)==v if rollback else not os.path.lexists(p) for p,v in extra.items()),'EXTRA')
 modified=True
 replace(after,not rollback)
 system('start');health()
 need(all(safe(p)==v for p,v in after.items()),'READBACK')
 put(state/'status',b'ROLLED_BACK' if rollback else sha(patched).encode())
except BaseException:
 try:
  if modified:
   system('stop');replace(before,rollback)
 finally:system('start')
 raise
print('NATIVE_OK',module,job,digest)
PY
