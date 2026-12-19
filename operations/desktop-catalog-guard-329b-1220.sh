#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import tempfile,zipfile,stat,io,shutil
digest='476a11454cc661e7a81b2472e2fe96fb448a5fc58cb1e265a47c7142be8081a3'
rid='6a80e9bea085367de3ce173deaa908898bf344f52ff3f705935a40a4d885ea1d'
manifest='7e5ca7696a62bcb0aac1b7746ef15c5e07e96bf991b0acf02827a914e8d46102'
p=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert p.resolve()==p and p.stat().st_size==158256 and p.is_file()
raw=p.read_bytes()
assert sha(raw)==digest
os.umask(0o077)
parent=P('/run')
assert parent.resolve()==parent and parent.stat().st_uid==0
u=pwd.getpwnam('xuanjun-desktop')
with tempfile.TemporaryDirectory(prefix='xj-prices-qa-',dir=parent) as tmp:
 root=P(tmp)
 root.chmod(0o755)
 with zipfile.ZipFile(io.BytesIO(raw)) as z:
  for name in ('catalog_adapter.py','catalog-origin.json'):
   f=root/name;f.write_bytes(z.read('app/'+name));f.chmod(0o444)
 for n in ('public','history'):
  f=root/n;f.mkdir();os.chown(f,u.pw_uid,u.pw_gid);f.chmod(0o1700)
 f=root/'history/0.json';f.write_bytes((root/'catalog-origin.json').read_bytes());f.chmod(0o444)
 lock=root/'publish.lock';lock.touch();os.chown(lock,u.pw_uid,u.pw_gid);lock.chmod(0o600)
 check=root/'test.py'
 check.write_text("""import os,sys,json
from pathlib import Path
p=Path(__file__).parent
sys.path.insert(0,str(p))
import catalog_adapter as ca
from types import SimpleNamespace
c=ca.PublishedCatalog(SimpleNamespace(decode=json.loads),'isolated',None,p)
with c._locked():
 origin=c._origin()
 c._save(origin)
 assert c.public.read_bytes()==(p/'history/0.json').read_bytes()
 s=dict(origin,revision=1,items=[])
 c._save(s)
 assert c.public.read_bytes()==(p/'history/1.json').read_bytes()
 try:c._save(origin)
 except RuntimeError:pass
 else:raise Exception('stale accepted')
 for path in (p/'outside',p/'history/0.json'):
  try:path.write_bytes(b'denied')
  except OSError:continue
  raise Exception('unexpected write')
 assert not os.access('/var/lib/xuanjun-saas-catalog/public',os.W_OK)
""")
 check.chmod(0o444)
 flags=['ProtectSystem=strict','NoNewPrivileges=yes','PrivateNetwork=yes','ProtectHome=yes','PrivateTmp=yes','CapabilityBoundingSet=','ReadWritePaths='+' '.join(str(root/a) for a in ('history','public','publish.lock'))]
 run=subprocess.run(['systemd-run','--wait','--collect','--quiet','--pipe','--uid=xuanjun-desktop','--gid=xuanjun-desktop']+['-p'+f for f in flags]+['/usr/bin/python3.11','-IB',str(check)],capture_output=True,timeout=20)
 d={'code':run.returncode,'sandbox_ok':run.returncode==0,'reason':next((k for k in ['AttributeError','PermissionError','AssertionError','RuntimeError','FileNotFoundError','ImportError','ModuleNotFoundError','TypeError','ValueError'] if k.encode() in run.stderr),'none')}
d['cleaned']=not root.exists()
fd=os.open('/tmp/xj-sh-capacity-guardprice329b-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY