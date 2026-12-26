#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import tempfile,os,fcntl,hashlib,json,stat,sys,time,subprocess,io,zipfile,traceback
job='preflight'
pin='a6a2501ad38e6d87109c6759b010f13a060e96eadfdd10c5bc93d6981c96589e'
rollback=job=='rollback'
def report(t,v,tb):
 rows=traceback.extract_tb(tb)
 line=rows[-2 if rows[-1].name=='need' else -1].lineno
 sys.exit(20+line if 0<line<211 else 235)
sys.excepthook=report
def need(v):
 if not v:raise ValueError('CHECKOUT_RELEASE')
def read(p):
 need(p.resolve()==p and p.is_file() and not p.stat().st_mode&2)
 return p.read_bytes()
def sha(b):return hashlib.sha256(b).hexdigest()
def write(p,b,ref=None):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  if ref:
   st=ref.stat()
   os.fchown(f.fileno(),st.st_uid,st.st_gid)
   os.fchmod(f.fileno(),stat.S_IMODE(st.st_mode))
  f.write(b);f.flush();os.fsync(f.fileno())
 os.replace(f.name,p)
def system(cmd):
 subprocess.run(['/usr/bin/systemctl',cmd,'xuanjun-customer-center.service'],timeout=45,capture_output=True,check=True)
def probe(url,post=False):
 cmd=['/usr/bin/curl','--noproxy','*','-s','--max-time','6','--resolve','xuanjunai.xin:443:127.0.0.1','-o','/dev/null','-w','%{http_code}']
 if post:cmd+=['-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','--data','{"action":"me"}']
 return subprocess.check_output(cmd+['https://xuanjunai.xin'+url],timeout=9)
def health():
 for _ in range(18):
  try:
   system('is-active')
   need(probe('/customer/center/')==b'200' and probe('/customer/center/api/enterprise',True)==b'403')
   need(probe('/customer/checkout/start/chapter-editor/')==b'303')
   for k in keys:need(probe('/customer/checkout/start/'+k+'/')==b'403')
   return
  except (subprocess.SubprocessError,ValueError):time.sleep(1)
 raise RuntimeError('CASE_GATE')
app=P('/usr/local/lib/xuanjun-customer-center')
base=P('/var/lib/xj-cloud-release-intake')/('saas-cases-'+pin[:20])
lock=P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
raw=read(P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip'))
need(sha(raw)==pin)
z=zipfile.ZipFile(io.BytesIO(raw))
need(sorted(z.namelist())==['case_market.py','patch.json'])
patch=json.loads(z.read('patch.json'))
keys={'patent-research','copyright','trademark'}
paths={'catalog_adapter.py','saas_checkout_projection.py','saas_bundle_prices.py','cases_route.py','pr122_customer_http.py'}
need(set(patch['edits'])==paths and base.resolve()==base and (base.is_dir() if rollback else not base.exists()))
public=P('/var/lib/xuanjun-saas-catalog/public/catalog.json')
def closed():
 rows=[i for i in json.loads(read(public))['items'] if i['key'] in keys]
 need(len(rows)==3 and {i['key'] for i in rows}==keys and all(i['checkoutEnabled'] is False and i['checkoutPath'] is None for i in rows))
closed()
mf=app/'CUSTOMER_MANIFEST.json'
before=read(mf);data=json.loads(before)
index={r['path']:r for r in data['files']}
need(len(index)==len(data['files']))
src={};dest={}
for n in sorted(paths):
 k='scripts/'+n
 p=app/k;v=read(p)
 need(index[k]['size']==len(v) and index[k]['sha256']==sha(v))
 src[p]=v
 prior=read(base/n) if rollback else v
 sep=b'\r\n' if b'\r\n' in prior else b'\n'
 nxt=prior
 edits=[]
 for a,b in patch['edits'][n]:
  a,b=[s.encode().replace(b'\n',sep) for s in (a,b)]
  need(nxt.count(a)==1 and b not in nxt)
  nxt=nxt.replace(a,b);edits.append((a,b))
 check=nxt
 for a,b in reversed(edits):
  need(check.count(b)==1);check=check.replace(b,a)
 need(check==prior and (not rollback or nxt==v))
 dest[p]=prior if rollback else nxt
 compile(dest[p],k,'exec')
 index[k].update(sha256=sha(dest[p]),size=len(dest[p]))
added='scripts/case_market.py'
extra=app/added
body=z.read('case_market.py')
need(sha(body)==patch['source'])
compile(body,added,'exec')
if rollback:
 need(read(base/'active')==sha(before).encode())
 need(read(extra)==body and index.pop(added)['sha256']==sha(body))
else:
 need(not os.path.lexists(extra) and added not in index)
 index[added]=dict(path=added,size=len(body),sha256=sha(body))
data['files']=[index[k] for k in sorted(index)]
after=json.dumps(data,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
health()
if job=='preflight':sys.exit(0)
need(job in ('activate','rollback'))
if not rollback:
 base.mkdir(mode=0o700)
 for p,v in src.items():write(base/p.name,v)
 write(base/'original',before)
else:
 need(json.loads(read(base/'original'))==data)
 after=read(base/'original')
def install(files,m,add):
 if add:write(extra,body,app/'scripts/cases_route.py')
 for p,v in files.items():write(p,v,p)
 if not add and extra.exists():
  need(read(extra)==body);extra.unlink()
 write(mf,m,mf)
modified=False
try:
 system('stop')
 closed()
 need(read(mf)==before and all(read(p)==v for p,v in src.items()))
 need(read(extra)==body if rollback else not os.path.lexists(extra))
 modified=True
 install(dest,after,not rollback)
 system('start');health()
 need(read(mf)==after and all(read(p)==v for p,v in dest.items()))
 write(base/'active',b'reverted' if rollback else sha(after).encode())
except BaseException:
 try:
  if modified:
   system('stop');install(src,before,rollback)
 finally:system('start')
 health()
 raise
PY
