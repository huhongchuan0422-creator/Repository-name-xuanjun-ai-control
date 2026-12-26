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
state=P('/var/lib/xj-cloud-release-intake/center-account-8-1219/saas-admin-catalog-2')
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
guard='deploy/pr122-customer-center/ui/management/app.css'
guard_bytes=read(app/guard)
assert rows[guard]['sha256']==sha(guard_bytes) and rows[guard]['size']==len(guard_bytes)
guard='deploy/pr122-customer-center/ui/management/index.html'
guard_bytes=read(app/guard)
assert rows[guard]['sha256']==sha(guard_bytes) and rows[guard]['size']==len(guard_bytes)
names=['deploy/pr122-customer-center/ui/management/app.js']
before={};after={}
from base64 import b64decode
for k in names:
 p=app/k;v=read(p);r=rows[k]
 assert r['sha256']==sha(v) and r['size']==len(v)
 before[p]=v
 if job=='rollback':
  assert sha(v)==json.loads(read(state/'active.json'))[k]
  b=read(state/p.name)
 else:
  prefix=b'/*modules*/'
  suffix=b'/*endModules*/'
  assert v.count(prefix)==v.count(suffix)==1
  head,_,rest=v.partition(prefix)
  raw,_,tail=rest.partition(suffix)
  old=json.loads(raw)
  keys={row['key'] for row in old}
  additions=b64decode('W3sia2V5IjoiY29weXJpZ2h0IiwibmFtZSI6Iui9r+iRl+eUs+ivtyIsImRlc2NyaXB0aW9uIjoi6L2v6JGX55Sz6K+35Yqe55CG5pyN5Yqh6LS577yM5a6Y6LS55Y+m6K6h44CCIiwic3VnZ2VzdGVkQ255IjpudWxsLCJiaWxsaW5nTW9kZSI6InVzYWdlIiwidW5pdCI6IuWFgy/ku7YiLCJjYXRlZ29yeSI6IuWujOaVtOezu+e7nyIsInJlZnMiOiJFTlQtRlgtMDEifSx7ImtleSI6InRyYWRlbWFyayIsIm5hbWUiOiLllYbmoIfnlLPor7ciLCJkZXNjcmlwdGlvbiI6IuWVhuagh+eUs+ivt+WKnueQhuacjeWKoei0ue+8jOWumOi0ueWPpuiuoeOAgiIsInN1Z2dlc3RlZENueSI6bnVsbCwiYmlsbGluZ01vZGUiOiJ1c2FnZSIsInVuaXQiOiLlhYMv5Lu2IiwiY2F0ZWdvcnkiOiLlrozmlbTns7vnu58iLCJyZWZzIjoiRU5ULUZYLTAxIn1d')
  new=json.loads(additions)
  assert 'community-merchant' in keys
  assert not keys.intersection(row['key'] for row in new)
  close=raw.rindex(b']')
  added=b','+additions[1:-1]
  b=head+prefix+raw[:close]+added+raw[close:]+suffix+tail
  assert json.loads(raw[:close]+added+raw[close:])==old+new
  offset=len(head)+len(prefix)+close
  assert b[:offset]+b[offset+len(added):]==v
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
