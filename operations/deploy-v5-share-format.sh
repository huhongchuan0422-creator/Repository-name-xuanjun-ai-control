#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 - <<'PY'
import base64,fcntl,hashlib,os,re,subprocess,sys,tempfile,zlib
from pathlib import Path
web=Path('/var/www/xuanjun-video-studio-v5/video-studio/v5-20261204')
url='https://xuanjunai.xin/video-studio/v5-20261204/'
files={"draft-ui-f2b19e8c.js":["f2b19e8c0c51febcf48eab26ec25e26ce1cc662700b41a9781b4c0ff5a5b5a52","1bcb168f1f6c3a7f7508bb052c85e768233e9a6a87f61f1fca869e4e48863444"],"render-ui-76556f56.js":["76556f56e130855f561ca2cc8c0ed6fa2142caa509176af20e57c27cf69fe7cd","da9136ad214d437c2a54fade318bf6b4a19ff6e1980fa0209b50068b30483b94"],"draft-session-f4fc6283.js":["f4fc628397a6668bdf35906c2aecb7965820781246716f788ce03a26d5290a47","0569eb2dd810d043a1c7afb24c21c8b1bf45079264f14afa4aff49a43fa0c041"]}
patch=zlib.decompress(base64.b64decode('eNq1Vd9P21YUfuevuAuosWfHTkJJICGYhzFpUh+qsu0lSTVjX5O7OXZ27zXQBaR22hiV1jKEYN0PqWMb2gPSmFoqtgHtH1McwhP/ws61AyQDpq5S85D4+tx7vu9895wvNnEclEpNE45M3fNp3XR1m5oOTzHMGPG9lHPdsXLZ4UHtY4amdIhgevWOvvFxlLquppEypGYyaHy8T0HwYdzkxEINkzJ8CzuYYs/CHxIb+zeI94lEvEbA5Wa8F1m+xzjieI6XJjkl3nQnrlHccE0LS7pkFK71z2XTxflr/YNZ+PamWKMo69NETaJk18ZKRTJK5YJehZiahAjkq0tysQepbnKrVhJ4WvQo6TXOG8woVPSKXr5dYaNjieTJ/tcv735+sv/Dyf69k/3HJ/v3X95dqSo6+VeyKZPinlzA9fZ8hckSPJTN1Gfp1EiqqlQ0WRGrajOrLoiIXjD6q/8N9rZsyFBOhc0PyBdwXdCxJEWYhlZOVw1DElSMZFRLQdeTiliXM9UC6NAlUVlWtWJVGdCFPqc5XcxRQN3TJad3mrAseXgWfXDrhiTA5OKCJdCavEb9WSRCE5T6VEq2t3ePnjxq7+y0f1s8/nnlePV56+Fma2k9/GYrfj76/otwafHw763W+letjSUoFZAXOljEkd4qR6wLSbXDPlnViGe5gY2ZBDy0BvW5b/muPD8vlgHD1DPrOF41TMZmfWrLnYToMoLt56vhl5uHfz4AUkff7YUHa4cvNlr3toHa0cHK8cazbu4xwU46inlAvS51FqKez2XUQaTks2r2rOm7rwaV0DtiZibjkdGumgTROWdQnfMABcd5jTDN9usm8bQZ0yW2yc8TRGcFjlaj2IEE9pVjHZCUk53KjOBh6+JE9wajwrIZpGTFJCNmzvQiAisn8CwOBSFJRtH8QqugJpqsEZcEr1SxQ7Bri4oCLBc7YmazQkcl/oEXZygRy0ngER3tQJ77BRAakJLRph6iMPgRQPG1GMZ3AtQuExX22pgK4fK5oaGcM5TrVvXSaFRiJj8sDFLJ5PPglvDGZHc867xSik27l8tNk3IGE+4RBzOuIga5VTCvOVIP6kKKKO1IWuQceaWM596rUvxpAFlLDoaRVpuilfD57pvUnyE2iHfWkKX/oV/s3sX4ZtOi5pH0G+J3cdbD3Sft7cVwaSupuOYUdlkZfI87cHlVJXk23uHBanj/Qbi7eXjwY7j8R/vFo9a3P7WerrW398Ll9fb2ZvjXU3gvjOvh49gaOqYQFTWch2bN5y4pym9g74zmhE34u4AsNa2Acb+O6aTr85IXuK4Kyno4OsPiFzQ+FVnBqGhBcG8TEbuUoN35hEYJBEWzUmIwgSJTr/kudF0pES5vx0bcWttp/f4s9txw+ZfDvV8TYwPNaE4mmGU2sGQCdDxVhuZTMk08030fQA2jOwIXbxjwN7Ewqp8yGhvVbTIz9lEhUmJQtPRgOv3GlHi9DhTt8p7oo47PRC5Z7PsH+bhT4A==')).decode()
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
