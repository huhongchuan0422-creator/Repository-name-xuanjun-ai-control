#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import ast,fcntl,hashlib,io,json,os,re,sqlite3,stat,subprocess,tempfile,time,zipfile
from pathlib import Path

app=Path('/usr/local/lib/xuanjun-customer-center')
unit='xuanjun-customer-center.service'
manifest=app/'CUSTOMER_MANIFEST.json'
digest='dd8285fa435f0aedeba17b621ea3da995b55d72f29996790b7fc62797b5bcb78'
intake=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
vault=Path('/var/lib/xj-enterprise-wechat-intake/recipient')
creds=vault/'7abbbc948b86c76a20b1099000d1f69268ba2bda5673a53e0fd81d1dc9873092'
release=vault/('wallet-'+digest[:12])
dropdir=Path('/etc/systemd/system')/(unit+'.d')
drop=dropdir/'94-enterprise-qa01-wallet.conf'
mf='CUSTOMER_MANIFEST.json'
names={'pr122_customer_http.py','enterprise_accounts.py','pr122_customer_ops.py','center_stored.py','enterprise_native_transport.py'}
def sha(raw):return hashlib.sha256(raw).hexdigest()
def read(path):
 info=path.lstat()
 if not stat.S_ISREG(info.st_mode) or path.resolve()!=path or info.st_size>2**25:
  raise RuntimeError('FILE_SCOPE')
 return path.read_bytes()
def write(path,raw,attrs):
 fd,temp=tempfile.mkstemp(prefix='.wallet-',dir=path.parent)
 try:
  with os.fdopen(fd,'wb') as stream:
   os.fchown(stream.fileno(),attrs[0],attrs[1]);os.fchmod(stream.fileno(),attrs[2])
   stream.write(raw);stream.flush();os.fsync(stream.fileno())
  os.replace(temp,path)
 finally:
  Path(temp).unlink(missing_ok=True)
def attrs(path):
 v=path.lstat()
 return (v.st_uid,v.st_gid,stat.S_IMODE(v.st_mode))
def system(*args):
 subprocess.run(['/usr/bin/systemctl',*args],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30,check=True)
def active():
 system('is-active','--quiet',unit)
def code(path,post=False):
 args=['/usr/bin/curl','--noproxy','*','--max-time','6','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-o','/dev/null','-w','%{http_code}']
 if post:args+=['-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','--data','{"action":"me"}']
 return subprocess.check_output([*args,'https://xuanjunai.xin'+path],stderr=subprocess.DEVNULL,timeout=8).decode()
def health(expect):
 for _ in range(12):
  try:
   active()
   if code('/customer/center/api/enterprise',True)==expect:return
  except (OSError,subprocess.SubprocessError):pass
  time.sleep(.5)
 raise RuntimeError('HEALTH')
def qa_org():
 with sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True) as db:
  db.execute('PRAGMA query_only=ON')
  rows=db.execute("""SELECT a.id,o.id FROM accounts a JOIN enterprise_account_links l ON a.id=l.account
     JOIN enterprise_members m ON m.id=l.member JOIN enterprise_orgs o ON o.id=m.org
     JOIN center_stored_accounts w ON w.uid=a.id
     WHERE a.verified=1 AND m.enabled=1 AND m.role='admin' AND o.name=?""",
     ('玄钧客户端联调测试企业 01',)).fetchall()
 if len(rows)!=1 or sha(rows[0][0].encode())!='fb99673cea6bac6f8ab51ac42abffa2f922f762fd9e4472f22dc097e8b70b6ba' or not re.fullmatch(r'[A-Za-z0-9_-]{1,128}',rows[0][1]):
  raise RuntimeError('QA_SCOPE')
 return rows[0][1]

lock=Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock')
if lock.resolve()!=lock:raise SystemExit(78)
with lock.open('rb') as l:
 fcntl.flock(l,fcntl.LOCK_EX|fcntl.LOCK_NB)
 if release.exists() or drop.exists() or os.path.lexists(drop):raise SystemExit(79)
 try:
  active()
  baseline=code('/customer/center/api/enterprise',True)
  if baseline not in ('401','403'):raise RuntimeError('BASELINE_HTTP')
  archive=read(intake)
  if sha(archive)!=digest:raise RuntimeError('ARTIFACT_HASH')
  with zipfile.ZipFile(io.BytesIO(archive)) as z:
   if len(z.namelist())!=len(names)+1 or set(z.namelist())!=names|{'delta.json'}:raise RuntimeError('ARTIFACT_NAMES')
   files={name:z.read(name) for name in names}
   delta=json.loads(z.read('delta.json'))
  if set(delta['before'])!=names or set(delta['after'])!=names:raise RuntimeError('DELTA')
  oldmanifest=read(manifest)
  tree=json.loads(oldmanifest)
  original={}
  modes={}
  for name, raw in files.items():
   path=app/'scripts'/name
   if os.path.lexists(path):
    original[name]=read(path);modes[name]=attrs(path)
   actual=sha(original[name]) if name in original else None
   if actual!=delta['before'][name] or sha(raw)!=delta['after'][name]:raise RuntimeError('FILE_HASH')
   ast.parse(raw,name)
  paths=set()
  for row in tree['files']:
   path=row['path']
   if path in paths or not path or path.startswith('/') or '..' in Path(path).parts:raise RuntimeError('MANIFEST_SCOPE')
   paths.add(path)
   raw=read(app/path)
   if len(raw)!=row['size'] or sha(raw)!=row['sha256']:raise RuntimeError('MANIFEST_PREIMAGE')
   if path.startswith('scripts/') and path[8:] in files:
    proposed=files[path[8:]]
    row.update(size=len(proposed),sha256=sha(proposed))
  if not all('scripts/'+name in paths for name in original):raise RuntimeError('INDEX_REQUIRED')
  for name in names-original.keys():
   path='scripts/'+name
   if path in paths:raise RuntimeError('UNEXPECTED_INDEX')
   raw=files[name]
   tree['files'].append(dict(path=path,size=len(raw),sha256=sha(raw)))
  tree['files'].sort(key=lambda row:row['path'])
  newmanifest=json.dumps(tree,ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()+b'\n'
  manifestmode=attrs(manifest)
  keys=('enterprise-wechat-native.json','enterprise-wechat-signing-key.pem','enterprise-wechat-public-key.pem','enterprise-wechat-api-v3.key')
  for key in keys:
   if attrs(creds/key)!=(0,0,0o600):raise RuntimeError('CREDENTIAL_SCOPE')
  if dropdir.exists() and (dropdir.resolve()!=dropdir or dropdir.stat().st_uid!=0):raise RuntimeError('SYSTEMD_SCOPE')
  settings=dict(org=qa_org(),sp_appid='wx1d5f8873eaea5392',sub_appid='wx1d5f8873eaea5392',
     sub_mchid='1011288027',maximum_fen=1,notify_url='https://xuanjunai.xin/customer/center/wechat/topup-notify')
 except Exception:
  raise SystemExit(80)
 release.mkdir(mode=0o700)
 for name,raw in original.items():write(release/name,raw,(0,0,0o600))
 write(release/mf,oldmanifest,(0,0,0o600))
 config=release/'enterprise-wechat-wallet.json'
 write(config,json.dumps(settings).encode(),(0,0,0o600))
 write(release/'rollback.json',json.dumps(dict(before=delta['before'],after=delta['after'],manifest_before=sha(oldmanifest),manifest_after=sha(newmanifest),manifest_mode=manifestmode,modes=modes)).encode(),(0,0,0o600))
 config_lines=['[Service]','LoadCredential=enterprise-wechat-wallet.json:'+str(config)]
 config_lines += ['LoadCredential='+key+':'+str(creds/key) for key in keys]
 try:
  system('stop',unit)
  dropdir.mkdir(exist_ok=True,mode=0o755)
  write(drop, ('\n'.join(config_lines)+'\n').encode(),(0,0,0o644))
  for name,raw in files.items():write(app/'scripts'/name,raw,modes.get(name,modes['enterprise_accounts.py']))
  write(manifest,newmanifest,manifestmode)
  system('daemon-reload')
  system('start',unit)
  health(baseline)
  pid=int(subprocess.check_output(['/usr/bin/systemctl','show','-p','MainPID','--value',unit]).strip())
  root=Path(f'/proc/{pid}/root/run/credentials')/unit
  if not all((root/key).is_file() for key in (*keys,config.name)):raise RuntimeError('RUNTIME_CREDENTIALS')
  # A known-shape nonexistent notification must reach the signed handler and refuse anonymous input.
  if code('/customer/center/wechat/topup-notify/XJT'+('0'*28),True) not in ('400','403'):raise RuntimeError('NOTIFY_ROUTE')
  write(release/'state',b'ACTIVE',(0,0,0o600))
 except BaseException:
  try:
   system('stop',unit)
   drop.unlink(missing_ok=True)
   for name in names:
    path=app/'scripts'/name
    if name in original:write(path,original[name],modes[name])
    else:path.unlink(missing_ok=True)
   write(manifest,oldmanifest,manifestmode)
   system('daemon-reload')
   system('start',unit)
   health(baseline)
   write(release/'state',b'ROLLED_BACK',(0,0,0o600))
  except BaseException:
   raise SystemExit(82)
  raise SystemExit(81)
PY
