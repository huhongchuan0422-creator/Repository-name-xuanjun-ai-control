#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import tempfile,zipfile,stat,io,shutil
digest='576a33b22d9c980d4308bfa650fa39770e4abad6a98e29817f42a28bc801b002'
rid='993c94edb38f10c96b79c4c8ee11fd7c0a70d76d252ab57e7b2fd385459928fa'
manifest='b2f6924aa4a47eed75293e70854cc72fa23b6fc4fba23eaa89120221ffc327fa'
p=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert p.resolve()==p and p.stat().st_size==136301 and p.is_file()
raw=p.read_bytes()
assert sha(raw)==digest
os.umask(0o077)
parent=P('/var/lib/xj-cloud-release-intake')
assert parent.resolve()==parent and parent.stat().st_uid==0
assert shutil.disk_usage(parent).free>32000000
with tempfile.TemporaryDirectory(dir=parent) as tmp:
 root=P(tmp)
 with zipfile.ZipFile(io.BytesIO(raw)) as z:
  assert len(set(z.namelist()))==len(z.namelist())
  for x in z.infolist():
   dest=root/x.filename
   assert root in dest.resolve().parents and dest.resolve()==dest and x.filename.startswith(('deploy/','app/'))
   assert stat.S_IFMT(x.external_attr>>16) in (0,stat.S_IFREG) and x.file_size<=2000000
   dest.parent.mkdir(parents=True,exist_ok=True)
   dest.write_bytes(z.read(x))
 helper=root/'deploy/release.py'
 assert sha(helper.read_bytes())=='b695fd779354c98f74ba6d12bbc6abbef89d4e57824ab2449b05a2a0b135b7f6'
 def run(args):
  return subprocess.check_output(['/usr/bin/python3.11','-IB',str(helper)]+args+['--release',rid,'--manifest',manifest],timeout=10,stderr=subprocess.DEVNULL)
 proof=run(['verify',str(root/'app')])
 assert proof.split()==[b'OFFLINE_VERIFIED',str(len((root/'app/SHA256SUMS.txt').read_text().splitlines())).encode(),rid.encode()]
 audit=json.loads(run(['inspect']))
 d={k:v for k,v in audit.items() if type(v)==bool}
 d['candidate_absent']=audit['candidate']=='absent'
 d['registry_absent']=audit['registry']=='absent'
 d['verified']=True
 d['units']=len(audit['units_present'])
fd=os.open('/tmp/xj-sh-capacity-cloudproof321-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY