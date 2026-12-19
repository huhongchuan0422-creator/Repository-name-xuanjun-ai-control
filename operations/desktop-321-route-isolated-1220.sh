#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import tempfile,re,zipfile,io,ast
digest='576a33b22d9c980d4308bfa650fa39770e4abad6a98e29817f42a28bc801b002'
p=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert p.is_file() and p.resolve()==p and p.stat().st_size==136301
raw=p.read_bytes()
assert sha(raw)==digest
z=zipfile.ZipFile(io.BytesIO(raw))
source=z.read('deploy/release.py')
assert sha(source)=='b695fd779354c98f74ba6d12bbc6abbef89d4e57824ab2449b05a2a0b135b7f6'
modes={n.targets[0].id:ast.literal_eval(n.value) for n in ast.parse(source).body if isinstance(n,ast.Assign) and getattr(n.targets[0],'id',None) in ('MAINT','OFF')}
modes['ACTIVE']=z.read('deploy/xuanjun-desktop.conf')
conf=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert conf.resolve()==conf and conf.stat().st_uid==0
baseline=conf.read_bytes()
pin=b'0ec9d42d255477455b27cd6ae04f63971e1daf1154089112c578c0f7963b6b0c'
assert baseline.count(pin)>=10
match=re.findall(rb'(?m)^[ \t]*location = /customer/workspace/geo/ \{',baseline)
assert len(match)==1
marker=match[0]
d={'vhost':sha(baseline),'nginx_base':False}
os.umask(0o077)
with tempfile.TemporaryDirectory(dir='/var/lib/xj-cloud-release-intake') as tmp:
 t=P(tmp)
 main=P('/etc/nginx/nginx.conf').read_text()
 pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
 inc='\n'.join('    include '+str(t/'candidate' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
 test,n=re.subn(pattern,lambda _:inc,main)
 assert n==1
 (t/'nginx.conf').write_text(test)
 (t/'workspace-proxy.inc').write_bytes(z.read('deploy/workspace-proxy.inc'))
 directive=b'include '+bytes(t/'workspace.conf')+b';\n'
 candidate=baseline.replace(marker,directive+marker,1)
 assert candidate.replace(directive,b'',1)==baseline
 for phase in ('BASE','OFF','MAINT','ACTIVE','ROLLBACK'):
  if phase not in ('BASE','ROLLBACK'):
   (t/'workspace.conf').write_bytes(modes[phase].replace(b'/etc/xuanjun-desktop/workspace-proxy.inc',bytes(t/'workspace-proxy.inc')))
   (t/'candidate').write_bytes(candidate)
  else:(t/'candidate').write_bytes(baseline)
  r=subprocess.run(['nginx','-t','-c',str(t/'nginx.conf')],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,timeout=5)
  d[phase]=r.returncode==0
  if r.returncode:d[phase+'_error']=[k for k in ['duplicate','unknown directive','failed','not allowed','invalid','no such file','permission denied'] if k.encode() in r.stderr.lower()]
 d['nginx_base']=baseline==conf.read_bytes()
 d['uninstalled']=not P('/etc/nginx/snippets/xuanjun-desktop.conf').exists()
fd=os.open('/tmp/xj-sh-capacity-cloudroutes321-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY