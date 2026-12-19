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
if sha(old)!='2b2737b4852d627b024bda9ff9ae889f8f4119de048d5d4551b2b9e6c1df5e7c':sys.exit(31)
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
 target='voice-ui-'+after[:8]+'.js' if name.endswith('.js') else 'voice-'+after[:8]+'.css'
 write(root/target,data)
 if sha(read(target))!=after:sys.exit(34)
 if new.count(name.encode())!=1:sys.exit(35)
 new=new.replace(name.encode(),target.encode())
backup=Path(tempfile.mkdtemp(prefix='v5-voice-caption-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
if index.read_bytes()!=old:sys.exit(36)
write(index,new)
try:
 if read('')!=new:raise ValueError()
except:
 write(index,old)
 sys.exit(37)
PY

