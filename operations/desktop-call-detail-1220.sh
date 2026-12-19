#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import tempfile,zipfile,stat,io,shutil
digest='ee1ba7055daf1f7e14bdd99a1f972390fba9893fcb9eb04f755533553f700ef2'
rid='688327e77924935e67c30ee1019d90364ad059edd4d711d4c01598a996061c44'
manifest='94eb16272a962537fd2518404ed9d0b69e9342e854566e10f258593a1b1a7bcf'
p=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert p.resolve()==p and p.stat().st_size==160275 and p.is_file()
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
 js=(root/'app/public/desktop.js').read_text()
 assert "['\u7edf\u4e00\u8bbe\u7f6e',xj3.pages.wallet,xj3.pages.eco].includes(tab))showBenefits(benefits)" in js
 d['three_views']=True
 d['call_details']='data-cw-call' in js and b'entries=entries[::-1]' in (root/'app/collaboration.py').read_bytes()
 d['display_source']=b'X-XJ-Display' in (root/'app/gateway.py').read_bytes()
 d['nickname_live_match']=all(sha((P('/usr/local/lib/xuanjun-customer-center')/n).read_bytes())==h for n,h in [('scripts/pr122_customer_core.py','dcd591615e16ed4fbe5869621f14ec4235fd5d9849c6256e45726410cc70c895'),('scripts/pr122_customer_http.py','da9f4b9079b89edc4a916ca39fb6dc97ae0039aeef665e645c15e43e29b93c68')])
 d['verified']=True
 d['units']=len(audit['units_present'])
fd=os.open('/tmp/xj-sh-capacity-calls332-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY