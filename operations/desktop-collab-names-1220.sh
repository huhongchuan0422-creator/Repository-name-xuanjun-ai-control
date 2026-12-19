#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import tempfile,zipfile,stat,io,shutil
digest='1b1583f34e012b1b6b426ae2d1feb94a0bc3b988691fa8c618edfa6d020aea68'
rid='7d2d33010e8505fee116e38c03c0eddc114676afd29be8ea7d3b6fc31262892b'
manifest='8cd8cd5d1c2c9c0104fbbd690e0c0c44203cadd48c12f3df31645496151dbe73'
p=P('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
assert p.resolve()==p and p.stat().st_size==158960 and p.is_file()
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
 d['display_source']=b'X-XJ-Display' in (root/'app/gateway.py').read_bytes()
 d['nickname_live_match']=all(sha((P('/usr/local/lib/xuanjun-customer-center')/n).read_bytes())==h for n,h in [('scripts/pr122_customer_core.py','d48f68a7eb9fd809abc7eaba26308ea1804f719df57d3d1e7609ddb56f854dab'),('scripts/pr122_customer_http.py','b940291b807da7cfb738e63571f6463236bd25454cc860b91ef92396ba24623d')])
 d['verified']=True
 d['units']=len(audit['units_present'])
fd=os.open('/tmp/xj-sh-capacity-named331-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY