#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,hashlib,ast,pwd,json,re,zipfile
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
current=(base/'current').resolve(strict=True)
assert current.parent==(base/'releases').resolve(strict=True)
pub=current/'public'
cfg=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
engine=Path('/var/lib/xuanjun-project-publish/publish.py').read_text()
assert hashlib.sha256(engine.encode()).hexdigest()=='0c0f71bc0aa09d4454a7e96bccaff07ccc53257ee7c60b3badd37a2c4d101bff'
D=dict(release=current.name,public=pub.is_dir(),orbit=(pub/'global-orbit').is_dir(),home_alias='home-living' in cfg,root_active=str(base/'current/public') in cfg)
for site,sha in [('cn','767465c52e689f5e2c4d17135b15cebccc5e9f7e16891c181ee224796158ac1a'),('global','78855b1435951b01684d8f45df9bb59b5c7b72cde61b1f49b2ca8e629e884d19')]:
 p=pub/'home-living'/site
 z=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+sha+'.zip')
 assert z.resolve()==z and hashlib.sha256(z.read_bytes()).hexdigest()==sha
 with zipfile.ZipFile(z) as a:
  D[site]=[p.exists(),p.resolve()==p,len(list(p.rglob('*'))),len(a.namelist()),all(x.startswith(site+'/') for x in a.namelist())]
D['features']={k:k in engine for k in ['ABSENT','MISSING','absent','missing','mkdir','unlink','extractall','is_file','is_dir','allow_apply','before','old','plan','rollback','is_relative_to']}
wrapper=Path('/usr/local/libexec/xj-shanghai-registered-publish').read_text()
D['wrapper']=[x.strip()[:170] for x in wrapper.splitlines() if any(k in x for k in ['operate','inbox','reg=','state=','/srv/','runner=','project','release','except','import ']) and not any(k in x.lower() for k in ['key','token','password','secret'])][:24]
D['contract']=[l.strip()[:180] for l in engine.splitlines() if any(k in l for k in ['inbox','raw','sha256','read_bytes','json.loads','limit','TAG','ops-','zip','release','runner','except ']) and not any(k in l.lower() for k in ['token','key','password','secret'])][:32]
D['mapping']=[l.strip()[:140] for l in cfg.splitlines() if ('xj_locale21_root' in l or 'current/public' in l or 'global-orbit' in l)][:7]
D['home']=[(pub/'home-living').exists(),(pub/'home-living').resolve()==pub/'home-living',pub.stat().st_uid]
D['roots']=[x.strip()[:160] for x in cfg.splitlines() if x.strip().startswith('root ')][:4]
fd=os.open('/tmp/xj-sh-capacity-furnplanerr-1228.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(D,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
