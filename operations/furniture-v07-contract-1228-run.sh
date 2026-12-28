#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,json,hashlib,stat,re,ast,pwd
from pathlib import Path
reg=Path('/etc/xj-shanghai-registered-publish')
engine=Path('/var/lib/xuanjun-project-publish/publish.py')
D={'engine':hashlib.sha256(engine.read_bytes()).hexdigest()}
fields=set()
for n in ast.walk(ast.parse(engine.read_text())):
 if isinstance(n,ast.Constant) and type(n.value)==str and re.fullmatch('[a-z_]{1,36}',n.value):fields.add(n.value)
D['fields']=sorted(fields)[:130]
D['formats']=[]
for p in reg.glob('*.json'):
 if p.resolve()!=p or p.stat().st_uid!=0:continue
 r=json.loads(p.read_bytes())
 if 'releases' not in r:continue
 for release in r['releases'].values():
  if not release.get('files'):continue
  name,row=next(iter(release['files'].items()))
  entry=dict(top=sorted(r),release=sorted(release),member={k:('sha' if re.fullmatch('[a-f0-9]{64}',str(v)) else type(v).__name__) for k,v in row.items()},abs=name.startswith('/'),nested='/' in name,mode=oct(p.stat().st_mode&511),target_is_dir=Path(r['target']).is_dir(),same_webroot=r['target'].startswith('/var/www/wenwenwenyiyiyi.work'))
  if entry not in D['formats']:D['formats'].append(entry)
for site in ('cn','global'):
 p=Path('/var/www/wenwenwenyiyiyi.work/home-living')/site
 D[site]=[p.exists(),p.resolve()==p,len(list(p.rglob('*')))]
D['website']=[p.name for p in Path('/etc/nginx/conf.d').glob('*xuanjunai*conf')][:3]
fd=os.open('/tmp/xj-sh-capacity-furncontract-1228.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(D,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
