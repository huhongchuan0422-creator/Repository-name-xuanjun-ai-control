#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import tempfile,zipfile,stat,io,shutil
digest='6021a720944924399b16efd92a10761981dc96c02aef7bcd8726a1576a7d2f7d'
rid='1e9741dcc6875170def0e32784d2274f7b7e54f3280f508c6be266078a760c5b'
manifest='18406d3237d1b78c7efa10d1825e5f44d5806e46e76851fea5a3a5d16bced0c4'
p=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert p.resolve()==p and p.stat().st_size==158521 and p.is_file()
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
  service=z.read('deploy/xuanjun-desktop.service').decode().splitlines()
  rules=[line for line in service if '/var/lib/xuanjun-saas-catalog/' in line]
  assert rules==['ReadWritePaths=-/var/lib/xuanjun-saas-catalog/history -/var/lib/xuanjun-saas-catalog/public -/var/lib/xuanjun-saas-catalog/publish.lock','ReadOnlyPaths=-/var/lib/xuanjun-saas-catalog/history/0.json']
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
 import sqlite3
 from contextlib import closing
 db=p/'history/qa.db'
 with closing(sqlite3.connect(db)):pass
 c.g.DB=db
 c.g.scope=lambda db,c:None
 c.config=lambda:{}
 s=dict(origin,revision=2,items=[dict(origin['items'][0],prices={'CNY':'2.01','USD':'0.20'})])
 c._save(s)
 c.latest=lambda db:s
 def unavailable(snap):raise OSError('test')
 c._recheck=unavailable
 try:c._recover()
 except OSError:pass
 else:raise AssertionError()
 assert not c.public.exists()
 assert (p/'public/.withdrawn').read_bytes()==(p/'history/2.json').read_bytes()
 c._save(dict(origin,revision=3,items=[]))
 assert c.public.read_bytes()==(p/'history/3.json').read_bytes()
""")
 check.chmod(0o444)
 flags=['ProtectSystem=strict','NoNewPrivileges=yes','PrivateNetwork=yes','ProtectHome=yes','PrivateTmp=yes','CapabilityBoundingSet=',*[rule.replace('/var/lib/xuanjun-saas-catalog/',str(root)+'/') for rule in rules]]
 run=subprocess.run(['systemd-run','--wait','--collect','--quiet','--pipe','--uid=xuanjun-desktop','--gid=xuanjun-desktop']+['-p'+f for f in flags]+['/usr/bin/python3.11','-IB',str(check)],capture_output=True,timeout=20)
 d={'code':run.returncode,'sandbox_ok':run.returncode==0,'reason':next((k for k in ['AttributeError','PermissionError','AssertionError','RuntimeError','FileNotFoundError','ImportError','ModuleNotFoundError','TypeError','ValueError'] if k.encode() in run.stderr),'none')}
d['cleaned']=not root.exists()
base=P('/var/lib/xuanjun-saas-catalog')
for key,item in [('parent',''),('public','public'),('history','history'),('lock','publish.lock')]:
 target=base/item
 d[key+'_exists']=target.exists()
 d[key+'_writable']=subprocess.run(['/usr/bin/test','-w',str(target)],user=u.pw_uid,group=u.pw_gid,extra_groups=[],stderr=subprocess.DEVNULL).returncode==0
d['origin_readable']=subprocess.run(['/usr/bin/test','-r',str(base/'history/0.json')],user=u.pw_uid,group=u.pw_gid,extra_groups=[],stderr=subprocess.DEVNULL).returncode==0
fd=os.open('/tmp/xj-sh-capacity-guardprice330-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY