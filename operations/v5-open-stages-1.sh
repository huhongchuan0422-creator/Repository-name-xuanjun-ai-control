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
if sha(old)!='0ddf974525a908ca2e0b944b0d760fa3f46944cdc91ac4ede0b2912d71bcc23f':sys.exit(31)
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
if sha((root/'cut-stages-7760e5c6.js').read_bytes())!='7760e5c68161895056375c3a11b42dfdf4c05f6250e782ca2a160eb657e1bb2f':sys.exit(39)
new=new.replace(b'<script src="cut-nav-',b'<script src="cut-stages-7760e5c6.js"></script><script src="cut-nav-')
if sha((root/'cut-nav-14aebfae.js').read_bytes())!='14aebfaed23439b6505c6a780a513e4f8b5e57faa83edd29145cbac700713b5e':sys.exit(39)
new=new.replace(b'cut-nav-92144128.js',b'cut-nav-14aebfae.js')
if sha((root/'cut-frames-93a30c7b.js').read_bytes())!='93a30c7b17701e854206da4ce99b915cb2e11c2161ce290c1afba7d02335adfa':sys.exit(39)
new=new.replace(b'cut-frames-67a89ee2.js',b'cut-frames-93a30c7b.js')
if sha((root/'cut-workbench-04c7da78.js').read_bytes())!='04c7da78a0ef5b199eb63e5d4b87fcfaf2899b97d426d5a908eb46506965f888':sys.exit(39)
new=new.replace(b'cut-workbench-1d80eced.js',b'cut-workbench-04c7da78.js')
if sha(new)!='c1c6271d0b9df6395748dfbdb4665573dfcda9d051b9438bc746a11972dc72ab':sys.exit(40)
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

