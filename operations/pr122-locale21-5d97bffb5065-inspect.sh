#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,os,pwd,hashlib,subprocess
from pathlib import Path
base=Path('/var/lib/xuanjun-saas-catalog')
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
sha=lambda v:hashlib.sha256(v).hexdigest()
paths=[base,base/'public',base/'public/catalog.json',base/'publish.lock',base/'history',base/'history/0.json']
assert all(p.resolve()==p for p in paths)
d={}
for name,f in zip(['root','public','file','lock','history','first'],paths):
 d[name]=[oct(f.stat().st_mode&511),f.stat().st_uid,f.stat().st_gid] if f.exists() else None
raw=paths[2].read_bytes()
d['sha']=sha(raw);d['rev']=json.loads(raw)['revision']
d['route']=conf.read_text().count('/api/public/saas/catalog/v1')
try:
 u=pwd.getpwnam('xuanjun-customer')
 d['uid']=u.pw_uid
 pid=os.fork()
 if pid==0:
  os.initgroups(u.pw_name,u.pw_gid);os.setgid(u.pw_gid);os.setuid(u.pw_uid)
  os._exit(sum((1<<i) for i,f in enumerate(paths) if os.access(f,os.W_OK)))
 d['writeMask']=os.waitpid(pid,0)[1]>>8
except KeyError:d['uid']=None
fd=os.open('/tmp/pr122-locale21-5d97bffb5065-meta.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o644)
with os.fdopen(fd,'w') as o:
 os.fchmod(fd,0o644)
 o.write(json.dumps(dict(stage='checked',state='inventory',status=d,current=sha(conf.read_bytes())))+'\n')
PY
