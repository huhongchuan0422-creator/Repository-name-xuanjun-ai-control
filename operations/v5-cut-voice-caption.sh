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
if sha(old)!='2cfbdbee8835044a839db775728423dad02c71f57ab99e28e67fc65dc79bda88':sys.exit(31)
def read(name):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
new=old
for name,(before,after,parts) in json.loads(zlib.decompress(base64.b64decode('eNo1kMtu2lAURf/F45vq3Me5j0oZOFQhFIpSKLax5cF9OUBssER4Keq/VybqYEtra0+21mdyPmx9fDhtH6QKugFPv+2Oyfcq+V9tVI557ayCyL1puAAWuOHeKy6Mk5ErISWPwUUXrIoRgwYZZEISieDBSlRogqcNUkRJhdKKU3SobJTKMx6ZDtGoJmrwzmkuA1ojojU0IVUFRAsONUkmo/QxIRVlFIFwXZNKC4aEUlQ1qSgIzQmjNamMBEUYDIQKCNX3GbkgVNYksfv52W3f+ukSP9ZFeljzrH39Iw7xcnibjNIhp9kWdyFfHcM4E+FHP/DpziO8lcXTcZ3P2+nIuOLlSS2KDZQ5vpf5olmN210Ym73vni923O6a7HqJkH041vcF0HM5bjubZ7cmu9Jfu/RSPl9p2a0uZQvnkq+OP2++n+0XN5vDYfr760+zfO9nXdm7l0Xrt5vhi3nt5rRcIpTFBiajdTdJHwc3RmkkjN8dcCRUDGaMBk2UGZBLIQkTNakkKPySSEECEkYp1HX99x+LapmG'))).items():
 original=(root/name).read_bytes()
 if sha(original)!=before:sys.exit(32)
 data=b''.join(base64.b64decode(p) if isinstance(p,str) else original[p[0]:sum(p)] for p in parts)
 if sha(data)!=after:sys.exit(33)
 if name.endswith('.js'):subprocess.run(['node-22','--check','-'],input=data,check=True)
 target='voice-ui-'+after[:8]+'.js'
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

