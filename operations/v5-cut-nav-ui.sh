#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,subprocess,tempfile,hashlib,zipfile,io
from pathlib import Path
web=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf/preview')
index=web/'index.html'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(old)=='efab4d13509d2b156d45557ed6a84f72beb4a3b71e913da723a12060cc10831a'
digest='478cfb5645ef01b00b6c8e23e90c7b4863525d3be88f7d7f30cd1e56b2c38034'
raw=Path('/srv/xj-shanghai-publish/registered-incoming/ops-'+digest+'.zip').read_bytes()
if sha(raw)!=digest:sys.exit(32)
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(n):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+n])
assets={}
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 for f in z.infolist():
  if not f.is_dir():assets[Path(f.filename).name]=z.read(f)
html=assets.pop('index.html')
assert sha(html)=='f1bc3f38cade39774a8b142c88108bcf0ef7ce5759560de3d205004435d9a75d'
css=assets.pop('cut-8c8abbe3.css')+b'\n@media(min-width:641px){.cut-panel [data-cut-shots] .cut-dock{padding-right:120px}}\n'
style='cut-'+sha(css)[:8]+'.css'
assets[style]=css
html=html.replace(b'cut-8c8abbe3.css',style.encode())
for n,data in assets.items():
 assert n.startswith('cut-') and n.encode() in html
 if n.endswith('.js'):subprocess.run(['node-22','--check','-'],input=data,check=True)
 write(web/n,data)
 assert read(n)==data
backup=Path(tempfile.mkdtemp(prefix='v5-cut-navigation-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
assert index.read_bytes()==old
write(index,html)
try:assert read('')==html
except:
 write(index,old)
 raise
PY

