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
if sha(old)!='c1c6271d0b9df6395748dfbdb4665573dfcda9d051b9438bc746a11972dc72ab':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
for target,(name,before,after,parts) in json.loads(zlib.decompress(base64.b64decode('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'))).items():
 original=(root/name).read_bytes() if name else b''
 if sha(original)!=before:sys.exit(32)
 data=b''.join(base64.b64decode(p) if isinstance(p,str) else original[p[0]:sum(p)] for p in parts)
 if sha(data)!=after:sys.exit(33)
 subprocess.run(['node-22','--check','-'],input=data,check=True)
 write(root/target,data)
 if read(target)!=data:sys.exit(34)
new=old
if sha((root/'cut-editor-4648e4fb.js').read_bytes())!='4648e4fb078bbd00c91889b579dd03bdd5b583ca3b131360189f325f91b7a899':sys.exit(39)
new=new.replace(b'cut-editor-1192f520.js',b'cut-editor-4648e4fb.js')
if sha((root/'cut-workbench-8b6de1d5.js').read_bytes())!='8b6de1d549ab788732fcb9b8483cc51360cf94c3cc8b548c7dce3990fb3a4fec':sys.exit(39)
new=new.replace(b'cut-workbench-04c7da78.js',b'cut-workbench-8b6de1d5.js')
if sha(new)!='06322d5086a184896117ae8d5ca127845e9f47ba18121a9cc979816f5a00d5e4':sys.exit(40)
backup=Path(tempfile.mkdtemp(prefix='v5-open-stages-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

