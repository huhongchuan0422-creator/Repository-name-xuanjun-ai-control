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
 catalog=P('/var/lib/xuanjun-saas-catalog')
 d['catalog_present']=(catalog/'public/catalog.json').is_file()
 d['history_ready']=(catalog/'history/0.json').is_file()
 d['catalog_service_account']=False
 try:
  user=pwd.getpwnam('xuanjun-desktop')
 except KeyError:pass
 else:
  d['catalog_service_account']=True
  d['catalog_write_dirs']=all(subprocess.run(['/usr/bin/test','-w',str(q)],user=user.pw_uid,group=user.pw_gid,extra_groups=[],stderr=subprocess.DEVNULL).returncode==0 for q in (catalog,catalog/'history',catalog/'public'))
 d['verified']=True
 d['units']=len(audit['units_present'])
fd=os.open('/tmp/xj-sh-capacity-prices329-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY