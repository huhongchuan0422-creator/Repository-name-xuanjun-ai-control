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
if sha(old)!='61c67177e014249ccfc8d85157df52bcbdae19b739ba365245193ca6929aeb28':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
new=old
for name,(before,after,parts) in json.loads(zlib.decompress(base64.b64decode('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'))).items():
 original=(root/name).read_bytes()
 if sha(original)!=before:sys.exit(32)
 data=b''.join(base64.b64decode(p) if isinstance(p,str) else original[p[0]:sum(p)] for p in parts)
 if sha(data)!=after:sys.exit(33)
 if name.endswith('.js'):subprocess.run(['node-22','--check','-'],input=data,check=True)
 target=name.replace('.','-'+after[:8]+'.')
 write(root/target,data)
 if sha(read(target))!=after:sys.exit(34)
 if new.count(name.encode())!=1:sys.exit(35)
 new=new.replace(name.encode(),target.encode())
backup=Path(tempfile.mkdtemp(prefix='v5-cut-next-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

