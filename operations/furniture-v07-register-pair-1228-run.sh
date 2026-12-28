#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,stat,zipfile,hashlib,json,fcntl,traceback,sys
from pathlib import Path
sys.excepthook=lambda *a:sys.exit(100+traceback.extract_tb(a[2])[-1].lineno)
base=Path('/var/www/wenwenwenyiyiyi.work')
reg=Path('/etc/xj-shanghai-registered-publish')
ops=Path('/var/lib/xuanjun-project-publish/shanghai-registered')
engine=Path('/var/lib/xuanjun-project-publish/publish.py')
assert hashlib.sha256(engine.read_bytes()).hexdigest()=='0c0f71bc0aa09d4454a7e96bccaff07ccc53257ee7c60b3badd37a2c4d101bff'
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
pub=base/'current/public'
assert pub.parent.resolve().name=='pr122-orbit21-e0ea8925-r2' and (pub/'global-orbit').is_dir() and not os.path.lexists(pub/'home-living')
assert 'home-living' not in Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
def safe(p):
 assert p.resolve()==p and p.is_dir() and p.stat().st_uid==0 and not p.stat().st_mode&0o022
for p in (reg,ops,base,base/'public-deltas'):safe(p)
assert reg.stat().st_mode&0o077==0 and ops.stat().st_dev==(base/'public-deltas').stat().st_dev
pairs=[]
for site,sha in [('cn','767465c52e689f5e2c4d17135b15cebccc5e9f7e16891c181ee224796158ac1a'),('global','78855b1435951b01684d8f45df9bb59b5c7b72cde61b1f49b2ca8e629e884d19')]:
 z=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+sha+'.zip')
 assert z.resolve()==z and z.stat().st_uid==988 and z.stat().st_nlink==1 and hashlib.sha256(z.read_bytes()).hexdigest()==sha
 files={}
 with zipfile.ZipFile(z) as a:
  assert len(a.infolist())==107 and sum(i.file_size for i in a.infolist())<=33554432
  for i in a.infolist():
   n=i.filename
   assert n.startswith(site+'/') and len(n.split('/'))==2 and Path(n).name not in ('','.','..') and n not in files and not i.is_dir() and stat.S_IFMT(i.external_attr>>16) in (0,stat.S_IFREG)
   assert Path(n).suffix.lower() in ['.jpg','.jpeg','.png','.webp','.html','.css','.js','.svg','.avif']
   files[n]={'old':None,'new':hashlib.sha256(a.read(i)).hexdigest()}
 assert site+'/index.html' in files
 project='furniture-v07-'+site
 release='v07-'+sha[:12]
 target=base/'public-deltas'/project/'home-living'
 assert not os.path.lexists(target.parent) and not os.path.lexists(ops/project)
 path=reg/(project+'.json')
 assert not os.path.lexists(path)
 for existing in reg.glob('*.json'):
  assert existing.resolve()==existing and existing.stat().st_uid==0
  current=json.loads(existing.read_bytes())
  assert str(target)!=current.get('target') and project!=current.get('project') and sha not in existing.read_text()
 data=dict(project=project,target=str(target),releases={release:dict(allow_apply=True,sha256=sha,files=files)})
 pairs.append((target,path,json.dumps(data,separators=(',',':')).encode()))
made=[];written=[]
try:
 for target,path,data in pairs:
  for p in [target.parent,target]:
   p.mkdir(mode=0o755);made.append(p);p.chmod(0o755);safe(p)
  assert not list(target.iterdir())
  with path.open('xb') as f:
   written.append(path);os.fchmod(f.fileno(),0o600);f.write(data);f.flush();os.fsync(f.fileno())
  assert path.read_bytes()==data
except BaseException:
 for p in reversed(written):p.unlink()
 for p in reversed(made):p.rmdir()
 raise
PY
