#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,hashlib,json,zipfile,io,fcntl,tempfile,subprocess,time,stat
job='preflight'
digest='11048c19e7e7616984ec454705f8b1178c79527f54cd367018147a2ddd541a99'
seed='ed4d87b49996e63a7de05d9a88becc6fa879fd24ba43eab0753bc3d3c9e16310'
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
def catalog(op):
 code="""import json,sqlite3,sys,time,os
from pathlib import Path
sys.path.insert(0,str(sys.argv[1]))
from scripts import shop_prices as s
root=Path('/var/lib/xuanjun-saas-catalog')
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=rw',uri=True,timeout=10,isolation_level=None)
op,seed=sys.argv[2:]
def go(o):
 return s.migrate(db,root,'saas-1226',int(time.time()),operation=o,prior_sha=seed,authorize=lambda:os.geteuid()!=0)
if op=='preview':
 if go(op)!=seed:raise SystemExit('CATALOG_DRIFT')
else:
 go(op)
 if op=='apply':go('verify')
print('CATALOG',op,json.loads((root/'public/catalog.json').read_bytes())['revision'])
"""
 subprocess.run(['/usr/sbin/runuser','-u','xuanjun-customer','--','/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','-c',code,str(app),op,seed],check=True,timeout=45)
raw=safe(P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip'))
need(sha(raw)==digest,'ARCHIVE')
z=zipfile.ZipFile(io.BytesIO(raw));d=json.loads(z.read('delta.json'))
old,new=d['before'],d['after'];extra=set(new)-set(old)
need(sorted(z.namelist())==sorted([*new,'delta.json']) and set(old)<set(new) and set(d['create'])==extra,'SCOPE')
mf=app/'CUSTOMER_MANIFEST.json'
previous=safe(mf);listing=json.loads(previous);rows={r['path']:r for r in listing['files']}
need(len(rows)==len(listing['files']),'DUPLICATE')
payload={};current={}
for k,h in new.items():
 p=app/k
 need(p.resolve()==p and app in p.parents,'PATH')
 payload[k]=z.read(k);need(sha(payload[k])==h,'DIGEST')
 if k.endswith('.py'):compile(payload[k],k,'exec')
 if p.exists():
  current[k]=safe(p)
  need(k in rows and rows[k]['sha256']==sha(current[k]),'MANIFEST '+k)
 else:need(k not in rows,'MISSING '+k)
import base64,zlib
key='scripts/pr122_customer_http.py'
pin='7b3641bf4d8b91535bb372fd81bd845a84e40303f75dc43ac0ffa6371af97fa8'
bundle=safe(P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip'))
need(sha(bundle)==pin,'8027_ARCHIVE')
with zipfile.ZipFile(io.BytesIO(bundle)) as src:
 name=P(key).name
 prior_http=src.read(name)
 need(json.loads(src.read('receipt.json'))['after'][name]==sha(prior_http),'8027_AFTER')
edits=json.loads(zlib.decompress(base64.b64decode('eJztVVFv0zAQft+vMH1JMrx04gm18gNCY6pUrdPgAdRWkWNfFq+JbdnOuoL479gJHUV0bWH0BWEplZXeXe677+676QlCU/8g1EM7TmFUjSwzQjuLRK2VcYjyWsjMOtAzucvXgG0qR36Yp1xYTR0rYwbSgcGN4NipBUicK77CtHFlMpM9fNy8uo+neSN5BZml1BKqdbpUZuHTY/6VagwDm96Ci6Pwf5QcCakHOsf7mTB0SeKQI7UWnO1LWkOSGqA8y1cObJwMmVtpIF8iITk8pKWrq2gQOXhw/XAfIlZS431J44qz1xGOQjRm7drIX7fb3AUTf6kEo04o2b+j97Qr/K8OBQDPKVv8odfufL5OA+z500wYcI2RyEJV+NroahW/Oj/Hvna4Lc4THIoCBZzcO6hV7dnKtFGFqAAJieLx5HJ0lU2uxp9wd728mGD/ZB9uRm/GyWB/t/7n7i9wh5nV5O3765ez3hDVwAU9s4ahvFL5YNYLHPppKwm5vrl4N/qIoLKAvPmxKD9wbNdnKVy5Vh33EIcQ+1zCuRewJKFR1iLSVqdVkTjB2xH4QpmCZOEXewrkLZBWcE5Pt0rcHl3bKFhIZho1FkwmeDR/QbyiIWXWsCxY63sl3kwxaY0OGJFn1slnF3okDkATJCzigvltIDkKbzoVVzpKCIm+az5lHrvv18Pih7O5b9KwErKfQj2uIK/ryojPcHjkluVHv61Ud3R2i+MZLIap+A3I/077hXE9mX8Dtf2Ueg==')))
def splice(raw,undo=False):
 for a,b in edits:
  if undo:a,b=b,a
  a,b=a.encode(),b.encode()
  need(raw.count(a)==1 and b not in raw,'HTTP_ANCHOR')
  raw=raw.replace(a,b)
 return raw
need(sha(splice(payload[key],True))==old[key],'HTTP_SCOPE')
patched=splice(prior_http)
need(splice(patched,True)==prior_http and patched.count(b'media-src blob:')==1,'HTTP_REVERSE')
compile(patched,key,'exec')
payload[key]=patched;old[key]=sha(prior_http);new[key]=sha(patched)
print('HTTP_8027',old[key],new[key])
actual={k:sha(v) for k,v in current.items()}
rollback=job=='rollback'
expected=new if rollback else old
if actual!=expected:
 for k in new:
  if actual.get(k)!=expected.get(k):print('MISMATCH',k,actual.get(k))
 raise SystemExit('PREIMAGE')
health()
if rollback:
 need(safe(state/'active')==sha(previous).encode(),'ROLLBACK_DRIFT')
 originals={k:safe(state/k) for k in old}
 need({k:sha(v) for k,v in originals.items()}==old,'BACKUP')
 prior=safe(state/'manifest')
 need(safe(state/'before')==sha(prior).encode(),'BACKUP_INDEX')
 catalog('check_rollback')
else:
 catalog('preview')
 for k,h in new.items():
  rows.setdefault(k,{'path':k}).update(size=len(payload[k]),sha256=h)
 listing['files']=[rows[k] for k in sorted(rows)]
 after=json.dumps(listing,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
 if job=='preflight':print('SAAS_PREFLIGHT_OK',digest);raise SystemExit(0)
 need(job=='activate','JOB')
 state.mkdir(mode=0o700)
 originals=current;prior=previous
 for k,v in originals.items():
  dst=state/k;dst.parent.mkdir(parents=True,exist_ok=True);put(dst,v)
 put(state/'manifest',prior);put(state/'before',sha(prior).encode())
def restore():
 for k,v in originals.items():put(app/k,v,app/k)
 for k in extra:(app/k).unlink(missing_ok=True)
 put(mf,prior,mf)
modified=False
system('stop')
try:
 need(safe(mf)==previous and all(safe(app/k)==v for k,v in current.items()),'DRIFT')
 if rollback:
  catalog('rollback');modified=True;restore()
 else:
  modified=True
  for k,v in payload.items():put(app/k,v,app/('scripts/shop_prices.py' if k in extra else k))
  put(mf,after,mf)
  catalog('apply')
 system('start');health()
 put(state/'active',b'ROLLED_BACK' if rollback else sha(after).encode())
except BaseException:
 system('stop')
 try:
  if modified:
   try:
    if not rollback and safe(mf)==after:
     catalog('rollback')
   finally:restore()
 finally:system('start')
 raise
print('SAAS_OK',job,digest)
PY
