#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,hashlib,json,zipfile,io,fcntl,tempfile,subprocess,time,stat
job='preflight'
digest='42ae0cf9280cc05265dc4505d30280f26931482721fb8a1724e383607010ac0e'
app=P('/usr/local/lib/xuanjun-customer-center')
state=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('saas-'+digest[:16])
lock=P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def need(v,msg):
 if not v:raise SystemExit(msg)
def sha(data):return hashlib.sha256(data).hexdigest()
def safe(p):need(p.resolve()==p and p.is_file(),'FILE '+p.name);return p.read_bytes()
def put(p,data,ref=None):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(data);f.flush()
  if ref:
   t=ref.stat();os.fchown(f.fileno(),t.st_uid,t.st_gid);os.fchmod(f.fileno(),stat.S_IMODE(t.st_mode))
  os.fsync(f.fileno())
 os.replace(f.name,p)
def system(cmd):
 subprocess.run(['/usr/bin/systemctl',cmd,'xuanjun-customer-center.service'],timeout=60,check=True,stdout=subprocess.DEVNULL)
def health():
 for _ in range(25):
  try:
   system('is-active')
   c=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-s','-o','/dev/null','-w','%{http_code}','-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','--data','{"action":"me"}','https://xuanjunai.xin/customer/center/api/enterprise'],timeout=5)
   if c in (b'401',b'403'):return
  except subprocess.SubprocessError:pass
  time.sleep(1)
 raise RuntimeError('HEALTH')
# The account center serves app.js from disk on every GET. No service restart or DB writes.
key='deploy/pr122-customer-center/ui/app.js'
target=app/key
mf=app/'CUSTOMER_MANIFEST.json'
raw=safe(P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip'))
need(sha(raw)==digest,'ARCHIVE')
z=zipfile.ZipFile(io.BytesIO(raw))
need(sorted(z.namelist())==sorted([key,'delta.json']),'SCOPE')
d=json.loads(z.read('delta.json'))
need(list(d['before'])==list(d['after'])==[key] and not d['create'] and not d['remove'],'FILES')
old,new=d['before'][key],d['after'][key]
payload=z.read(key)
need(sha(payload)==new and old!=new,'TARGET')
need(job in ['preflight','activate','rollback'],'JOB')
current=safe(target)
previous=safe(mf)
listing=json.loads(previous)
rows={r['path']:r for r in listing['files']}
need(len(rows)==len(listing['files']) and key in rows,'MANIFEST')
row=rows[key]
need(row['sha256']==sha(current) and row['size']==len(current),'MANIFEST_DIGEST')
def served(want):
 data=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--max-time','12','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','-H','Accept-Encoding: identity','https://xuanjunai.xin/customer/center/app.js'],timeout=15)
 need(sha(data)==want,'LIVE_APPLICATION')
rollback=job=='rollback'
health()
served(sha(current))
if sha(current)==(old if rollback else new):
 print('SAAS_CHAPTER_ALREADY',job,sha(current));raise SystemExit(0)
if sha(current)!=(new if rollback else old):
 print('CURRENT',sha(current));raise SystemExit('CHAPTER_PREIMAGE_CHANGED')
if job=='preflight':
 print('SAAS_CHAPTER_PREFLIGHT_OK',digest,old,new);raise SystemExit(0)
need(state.resolve()==state,'UNSAFE_STATE')
if rollback:
 payload=safe(state/'app.js')
 need(sha(payload)==old,'RESTORE_COPY')
else:
 state.mkdir(mode=0o700,exist_ok=True)
 if not (state/'app.js').exists():put(state/'app.js',current)
 need(safe(state/'app.js')==current,'BACKUP')
 if not (state/'manifest').exists():put(state/'manifest',previous)
row.update(size=len(payload),sha256=sha(payload))
after=json.dumps(listing,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
need(safe(target)==current and safe(mf)==previous,'DRIFT')
try:
 put(target,payload,target)
 put(mf,after,mf)
 need(safe(target)==payload and safe(mf)==after,'PERSIST')
 health();served(sha(payload))
 put(state/'active',sha(payload).encode())
except BaseException:
 need(safe(target) in [current,payload] and safe(mf) in [previous,after],'CONCURRENT_UPDATE')
 put(target,current,target);put(mf,previous,mf)
 health();served(sha(current))
 print('SAAS_CHAPTER_AUTO_RESTORED',sha(current))
 raise
print('SAAS_CHAPTER_OK',job,digest,sha(payload))
PY
