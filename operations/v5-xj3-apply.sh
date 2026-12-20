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
if sha(old)!='06322d5086a184896117ae8d5ca127845e9f47ba18121a9cc979816f5a00d5e4':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
part=Path('/var/backups/v5-xj3-a7b73edf70199500.part')
data=part.read_bytes()+zlib.decompress(base64.b64decode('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'))
if sha(data)!='a7b73edf701995001b9812ee7af9ff68e20cdd97a7b3457ed97852f10b3b7699':sys.exit(32)
subprocess.run(['node-22','--check','-'],input=data,check=True)
write(root/'video-xj3-a7b73edf.js',data)
if read('video-xj3-a7b73edf.js')!=data:sys.exit(34)
new=old.replace(b'</body>',b'<script src="video-xj3-a7b73edf.js"></script></body>')
if sha(new)!='b1ec16cac91491fa352e5cdc6d673321541a5d4f6bf4dda3206ded15e619bab7':sys.exit(35)
backup=Path(tempfile.mkdtemp(prefix='v5-xj3-a7b73edf-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
part.unlink()
PY

