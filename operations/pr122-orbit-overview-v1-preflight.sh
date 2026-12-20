#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,re,subprocess,stat,tempfile,time,signal,fcntl
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
assert (b/'current').resolve()==live
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert conf.resolve()==conf and conf.is_file()
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
job='pr122-orbit-overview-v1'
p=Path('/var/lib/xj-cloud-release-intake')/job
area=b/'public-deltas'/job
dest=area/'overview.json'
target='/api/public/task-center/overview/v1'
assert p.resolve()==p and dest.resolve()==dest
def check(path):
 r=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','--max-time','8','-w','%{http_code}','https://xuanjunai.xin'+path])
 return int(r[-3:]),r[:-3]
def live_assets():
 for url,h in [('/global-orbit/','e0ea8925011124b9992a92363a4d46a0e0cf34180fdf19adcb9eaa258918202e'),('/global-orbit/orbit-e799.js','96628db35829a5ab70febe2746cada22ed1a702ed754359f4a79a9a9ceaeaf7f')]:
  status,data=check(url)
  assert status==200 and sha(data)==h
live_assets()
assert check(target)[0]==404
assert not os.path.lexists(dest)
p.mkdir(mode=0o700,exist_ok=True)
assert p.stat().st_uid==0 and not p.stat().st_mode&0o077
if not area.exists():area.mkdir();area.chmod(0o755)
assert area.stat().st_uid==0 and not area.stat().st_mode&0o022
before=conf.read_bytes()
anchor=b'location = /global-orbit/orbit-e799.css {'
assert before.count(anchor)==1 and target.encode() not in before
block=("location = "+target+" { default_type application/json; expires -1; if ($request_method !~ ^(GET|HEAD)$) { return 405; } if (!-f "+str(dest)+") { return 503 '{\"error\":\"snapshot_unready\"}'; } alias "+str(dest)+"; }\n    " ).encode()
after=before.replace(anchor,block+anchor)
for name,data in [('before',before),('after',after)]:
 path=p/name
 assert path.resolve()==path
 if not path.exists():path.write_bytes(data)
 assert path.read_bytes()==data
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
includes='\n'.join('    include '+str(p/'after' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
(p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,check=True)
assert before==conf.read_bytes()
(p/'ok').write_text(sha(after))
PY
