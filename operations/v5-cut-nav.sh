#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,json,zlib,base64,hashlib,tempfile,subprocess
from pathlib import Path
root=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf/preview')
index=root/'index.html'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
if sha(old)!='c20a7f763d57d358daab5f99ff7fb47ba41b8c95c6448e8f6f3ab86837fa54be':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
data=zlib.decompress(base64.b64decode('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'))
if sha(data)!='9214412834286bda0db86562548f3ddccc5632c93541ac397fedb4562d6db8a8':sys.exit(32)
subprocess.run(['node-22','--check','-'],input=data,check=True)
write(root/'cut-nav-92144128.js',data)
if read('cut-nav-92144128.js')!=data:sys.exit(33)
new=old.replace(b'</body>',b'<script src="cut-nav-92144128.js"></script></body>')
if sha(new)!='0ddf974525a908ca2e0b944b0d760fa3f46944cdc91ac4ede0b2912d71bcc23f':sys.exit(34)
backup=Path(tempfile.mkdtemp(prefix='v5-cut-nav-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

