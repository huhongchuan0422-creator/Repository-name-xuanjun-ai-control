#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
from pathlib import Path
import os,tempfile,hashlib,subprocess
root=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf/preview')
index=root/'index.html'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=root,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(n):
 return subprocess.check_output(['curl','--max-time','5','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+n])
html=old
for name in ['cut-transfer-b343d627.js','cut-frames-40c8d5a5.js']:
 body=(root/name).read_bytes()
 assert sha(body).startswith(name[-11:-3]) and old.count(name.encode())==1
 if 'transfer' in name:
  key=b"  if(response.status===202)"
  message="""  if (!response.ok && (response.status>=500 || response.headers.get('content-type')?.includes('text/html'))) {
    throw Error(response.status===504 ? '等待处理超时，请稍后重试。' : '视频处理服务暂时繁忙，请稍后重试。');
  }
""".encode()
 else:
  key=b'        if (!result.ok) {'
  message="""        if (result.status>=500 || result.headers.get('content-type')?.includes('text/html')) {
          throw Error('读取平台作品超时或服务繁忙，请稍后重试。');
        }
""".encode()
 assert body.count(key)==1
 new=body.replace(key,message+key)
 target=name[:-11]+sha(new)[:8]+'.js'
 subprocess.run(['node-22','--check','-'],input=new,check=True)
 write(root/target,new)
 assert read(target)==new
 html=html.replace(name.encode(),target.encode())
backup=Path(tempfile.mkdtemp(prefix='v5-cut-status-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
assert index.read_bytes()==old
write(index,html)
try:assert read('')==html
except:
 write(index,old)
 raise
PY

