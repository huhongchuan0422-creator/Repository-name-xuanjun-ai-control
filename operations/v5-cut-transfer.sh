#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,subprocess,tempfile,hashlib,time,zipfile,io
from pathlib import Path
app=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf')
web=app/'preview'
index=web/'index.html'
server=app/'serve-preview.cjs'
sha=lambda b:hashlib.sha256(b).hexdigest()
old=index.read_bytes()
src=server.read_bytes()
if sha(old)!='8e9765166b62a51e4213e8f01d0d4e3579d61fb2f94c8dfd796ff4a08a027d9b':sys.exit(31)
digest='3e3e098459ee79109fea3c5e1a674311c26aa8c3ee68d44e4f941013adbebc73'
raw=Path('/srv/xj-shanghai-publish/registered-incoming/ops-'+digest+'.zip').read_bytes()
if sha(raw)!=digest:sys.exit(32)
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(name):
 return subprocess.check_output(['curl','--max-time','3','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def swap(s,a,b):
 if s.count(a)!=1:sys.exit(33)
 return s.replace(a,b)
assets={}
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 for f in z.infolist():
  if f.is_dir(): continue
  n=Path(f.filename).name
  data=z.read(f)
  if n=='index.html':
   html=data
   continue
  subprocess.run(['node-22','--check','-'],input=data,check=True)
  if n=='transfer.cjs':write(app/n,data)
  else:
   assert n.startswith('cut-') and n.endswith('.js')
   write(web/n,data)
   assets[n]=data
assert len(assets)==4
new=swap(src,b'http.createServer(async (req, res) => {',b"""const transport = require('./transfer.cjs');
http.createServer(async (req, res) => {""")
new=swap(new,b"  if (req.method === 'POST' && url.pathname === '/platform-shots')",b"""  if (req.method === 'POST' && ['/cut-part','/cut-result','/cut-release'].includes(req.url)) {
    if (req.headers.origin !== origin) return res.writeHead(403).end();
    try { return await transport.transfer(req,res); } catch { return res.writeHead(400).end(); }
  }
  if (req.method === 'POST' && url.pathname === '/platform-shots')""")
new=swap(new,b"require('./detect.cjs')(req)",b"require('./detect.cjs')(transport.consume(req))")
new=swap(new,b'new Response(req, { headers:',b'new Response(transport.consume(req), { headers:')
new=swap(new,b"res.writeHead(200, { 'Content-Type': 'video/mp4', 'Content-Length': video.length }).end(video);",b"transport.deliver(req,res,video,'video/mp4');")
subprocess.run(['node-22','--check','-'],input=new,check=True)
backup=Path(tempfile.mkdtemp(prefix='v5-cut-transport-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
(backup/'serve-preview.cjs').write_bytes(src)
def restart():
 subprocess.run(['systemctl','restart','xj-v5-a-cut-04'],check=True)
 for i in range(18):
  try:
   if read(''):return
  except Exception:pass
  time.sleep(.3)
 raise RuntimeError()
try:
 write(server,new)
 restart()
 for n,data in assets.items():
  if read(n)!=data:raise RuntimeError()
 write(index,html)
 if read('')!=html:raise RuntimeError()
except:
 write(index,old)
 write(server,src)
 restart()
 sys.exit(39)
PY

