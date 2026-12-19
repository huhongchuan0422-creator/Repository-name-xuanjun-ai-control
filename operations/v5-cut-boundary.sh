#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,subprocess,tempfile,hashlib
from pathlib import Path
web=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf/preview')
index=web/'index.html'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(old)=='069341b5cce3b7941d4ea54bc65455ff689324f203aa6ea4812ab18d13cd7786'
name='cut-transfer-449413de.js'
data=(web/name).read_bytes()
assert sha(data)=='449413de79d8f085c10c3361b85421bc4a9d653835232d4a9fbc771fa239d0f9'
new=data.replace(b"""    body=await new Response(body).blob();
    headers.set('Content-Type',body.type);""",b"""    const encoded = new Response(body);
    // The multipart boundary is case-sensitive. Blob.type lowercases it.
    headers.set('Content-Type', encoded.headers.get('Content-Type'));
    body=await encoded.blob();""")
assert new!=data
subprocess.run(['node-22','--check','-'],input=new,check=True)
target='cut-transfer-'+sha(new)[:8]+'.js'
html=old.replace(name.encode(),target.encode())
assert html!=old
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=web,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(n):
 return subprocess.check_output(['curl','--max-time','5','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+n])
write(web/target,new)
assert read(target)==new
backup=Path(tempfile.mkdtemp(prefix='v5-cut-boundary-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
write(index,html)
try: assert read('')==html
except:
 write(index,old)
 raise
PY

