#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 - <<'PY'
import base64,fcntl,hashlib,os,re,subprocess,sys,tempfile,zlib
from pathlib import Path
web=Path('/var/www/xuanjun-video-studio-v5/video-studio/v5-20261204')
url='https://xuanjunai.xin/video-studio/v5-20261204/'
files={"draft-ui-0f8d33c9.js":["0f8d33c96960a4ea24e084696ddf013c1adab10414f116d1470952a539015449","f2b19e8c0c51febcf48eab26ec25e26ce1cc662700b41a9781b4c0ff5a5b5a52"],"render-ui-8ab9d8e6.js":["8ab9d8e603770c1c7f4b4534cc28722179063e2c7b71d2da0a10ad13ddca9299","76556f56e130855f561ca2cc8c0ed6fa2142caa509176af20e57c27cf69fe7cd"]}
patch=zlib.decompress(base64.b64decode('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')).decode()
sha=lambda b:hashlib.sha256(b).hexdigest()
names={n:n.rsplit('-',1)[0]+'-'+h[1][:8]+'.js' for n,h in files.items()}
stage=11
sys.excepthook=lambda *_:os._exit(stage)
def write(path,data):
 with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as out:
  out.write(data)
  os.fchmod(out.fileno(),0o644)
 os.replace(out.name,path)
def local(name):
 return subprocess.check_output(['/usr/bin/curl','-fsS','--max-time','10','--resolve','xuanjunai.xin:443:127.0.0.1',url+name],timeout=12)
with open('/var/lock/xj-v5-frontend.lock','w') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 index=web/'index.html'
 old=index.read_bytes()
 if all(new.encode() in old for new in names.values()):
  assert all(sha(local(names[n]))==h[1] for n,h in files.items())
  sys.exit(0)
 new=old
 for n,target in names.items():
  token=('src="'+n+'"').encode()
  assert new.count(token)==1
  new=new.replace(token,('src="'+target+'"').encode())
 stage=12
 assets={}
 for part in patch.split('diff --git ')[1:]:
  n=part.splitlines()[0].split()[-1].split('/')[-1]
  raw=(web/n).read_bytes()
  assert sha(raw)==files[n][0]
  lines=raw.decode().replace('\r\n','\n').splitlines(keepends=True)
  hunks=re.split(r'^@@ -(\d+)(?:,(\d+))? \+[^\n]+\n',part,flags=re.M)
  for i in reversed(range(1,len(hunks),3)):
   count=int(hunks[i+1] or 1)
   at=int(hunks[i])-(1 if count else 0)
   lines[at:at+count]=[line[1:] for line in hunks[i+2].splitlines(keepends=True) if line.startswith('+')]
  data=''.join(lines).encode()
  assert sha(data)==files[n][1]
  subprocess.run(['/usr/bin/node-22','--check','-'],input=data,check=True)
  assets[names[n]]=data
 assert set(assets)==set(names.values())
 stage=13
 backup=Path(tempfile.mkdtemp(prefix='v5-link-editor.',dir='/var/backups'))
 (backup/'index.html').write_bytes(old)
 for n,data in assets.items():
  write(web/n,data)
  assert sha(local(n))==sha(data)
 stage=14
 try:
  write(index,new)
  assert local('')==new
 except Exception:
  write(index,old)
  raise
PY
