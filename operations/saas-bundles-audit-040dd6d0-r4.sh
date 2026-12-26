#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,hashlib,json,zipfile,io,fcntl,tempfile,subprocess,time,stat
import sys,traceback
def report(t,e,tb):
 sys.exit(15+traceback.extract_tb(tb)[0].lineno)
sys.excepthook=report
job='preflight'
digest='11b9ccf219dfb1028601b5b075b5677c7403bf205cfd8c4be228328d9912449c'
seed='ed4d87b49996e63a7de05d9a88becc6fa879fd24ba43eab0753bc3d3c9e16310'
app=P('/usr/local/lib/xuanjun-customer-center')
state=P('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('saas-'+digest[:16])
lock=P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def need(v,msg):
 if not v:raise SystemExit(140+list(new).index(k) if msg.startswith(('MANIFEST ','MISSING ')) else msg)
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
actual={k:sha(v) for k,v in current.items()}
rollback=job=='rollback'
expected=new if rollback else old

h='scripts/pr122_customer_http.py'
wd='7b3641bf4d8b91535bb372fd81bd845a84e40303f75dc43ac0ffa6371af97fa8'
expected['scripts/shop_management.py']='5da15cf07e5dad0b3441b0596f34e438a37491ede54375d4c997dfeaae4b26b9'
for i,k in enumerate(new):
 if k!=h and actual.get(k)!=expected.get(k):raise SystemExit(100+i)
w=app.parent
file=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+wd+'.zip')
if not file.exists():raise SystemExit(191)
incoming=safe(file)
if sha(incoming)!=wd:raise SystemExit(192)
with zipfile.ZipFile(io.BytesIO(incoming)) as kit:
 receipt=json.loads(kit.read('receipt.json'))
 if receipt['after'].get(P(h).name)!=actual[h]:raise SystemExit(193)
 if sha(kit.read(P(h).name))!=actual[h]:raise SystemExit(194)
health()
catalog('preview')
PY
