#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os,re,hashlib,stat,tempfile,json,fcntl,subprocess,sys,traceback
job='preflight'
def report(t,e,tb):sys.exit(20+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=report
lock=P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
app=P('/usr/local/lib/xuanjun-customer-center')
state=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/merchant-application-189e8d83')
def read(p):
 assert p.resolve()==p and p.is_file() and not p.stat().st_mode&2
 return p.read_bytes()
def sha(b):return hashlib.sha256(b).hexdigest()
def put(p,b):
 t=p.stat() if p.exists() else None
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  if t:os.fchown(f.fileno(),t.st_uid,t.st_gid);os.fchmod(f.fileno(),stat.S_IMODE(t.st_mode))
  f.write(b);f.flush();os.fsync(f.fileno())
 os.replace(f.name,p)
def health():
 subprocess.run(['/usr/bin/systemctl','is-active','--quiet','xuanjun-customer-center.service'],check=True,timeout=15)
mf=app/'CUSTOMER_MANIFEST.json'
manifest=read(mf)
data=json.loads(manifest);rows={r['path']:r for r in data['files']}
assert len(rows)==len(data['files'])
names=['scripts/modules.json','deploy/pr122-customer-center/ui/management/app.js']
before={};after={}
target='商家申请微信支付'
scope='按经营场景准备商家资料和结算账户，提交微信支付申请，按审核反馈补充材料并跟进签约。'
pattern=r'("key"\s*:\s*"merchant-onboarding"\s*,\s*"name"\s*:\s*")([^"]+)("\s*,\s*"description"\s*:\s*")([^"]+)(")'
for k in names:
 p=app/k;v=read(p);r=rows[k]
 assert r['sha256']==sha(v) and r['size']==len(v)
 before[p]=v
 if job=='rollback':
  assert sha(v)==json.loads(read(state/'active.json'))[k]
  b=read(state/p.name)
 else:
  s=v.decode('utf8')
  hits=re.findall(pattern,s)
  assert len(hits)==1
  a,name,c,desc,d=hits[0]
  assert name in ('商家入驻',target)
  assert desc in ('收集商家资料，审核入驻申请，退回补充并反馈结果。','填写微信支付申请资料、提交审核、按反馈补正并查看签约和开通进度。',scope)
  b=s.replace(a+name+c+desc+d,a+target+c+scope+d).encode()
  if k.endswith('.json'):
   expected=json.loads(v)
   obj=[i for i in expected['items'] if i['key']=='merchant-onboarding']
   assert len(obj)==1
   obj[0].update(name=target,description=scope)
   assert expected==json.loads(b)
 after[p]=b
 r.update(sha256=sha(b),size=len(b))
health()
if job=='preflight' or before==after:sys.exit(0)
if job=='activate':
 assert state.resolve()==state
 state.mkdir(mode=0o700)
 for p,v in before.items():put(state/p.name,v)
 put(state/'manifest.json',manifest)
else:
 assert job=='rollback'
 prior={r['path']:r for r in json.loads(read(state/'manifest.json'))['files']}
 assert all(prior[k]['sha256']==sha(after[app/k]) for k in names)
before[mf]=manifest
after[mf]=json.dumps(data,sort_keys=True,ensure_ascii=False,separators=(',',':')).encode()+b'\n'
assert all(read(p)==v for p,v in before.items())
try:
 for p,b in after.items():put(p,b)
 assert all(read(p)==v for p,v in after.items())
 health()
 if job=='activate':put(state/'active.json',json.dumps({k:sha(after[app/k]) for k in names}).encode())
except BaseException:
 for p,b in before.items():
  if read(p)==after[p]:put(p,b)
 raise
PY
