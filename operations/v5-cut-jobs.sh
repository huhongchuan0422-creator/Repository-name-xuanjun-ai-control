#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,subprocess,tempfile,hashlib,zipfile,io,time
from pathlib import Path
app=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf')
web=app/'preview'
index=web/'index.html'
server=app/'serve-preview.cjs'
old=index.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(old)=='dc5b0cf2a02abbc0441b20fdf37d7ea89be0fe489314b13e4fc1d5774dc4196e'
digest='1c8f3eda639bff3a28df3951fb6951095c859e702f29f14c7f965f620894f53b'
raw=Path('/srv/xj-shanghai-publish/registered-incoming/ops-'+digest+'.zip').read_bytes()
if sha(raw)!=digest:sys.exit(32)
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(n):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+n])
def swap(s,x,y):
 if s.count(x)!=1:sys.exit(33)
 return s.replace(x,y)
assets={}
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 for f in z.infolist():
  if not f.is_dir():assets[Path(f.filename).name]=z.read(f)
assert set(assets)=={'transfer.cjs','jobs.cjs','cut-transfer.js','cut-render.cjs'}
client=assets.pop('cut-transfer.js')
target='cut-transfer-'+sha(client)[:8]+'.js'
html=swap(old,b'cut-transfer-dda0731b.js',target.encode())
src=server.read_bytes()
src=swap(src,b"http.createServer(async (req, res) => {",b"""const jobs=require('./jobs.cjs');
http.createServer(async (req, res) => {""")
src=swap(src,b"  if (req.method === 'POST' && url.pathname === '/cut-render')",b"""  if (req.method === 'POST' && url.pathname === '/cut-status') {
    if (req.headers.origin!==origin) return res.writeHead(403).end();
    return jobs.status(req,res);
  }
  if (req.method === 'POST' && url.pathname === '/cut-render')""")
src=swap(src,b"      const video = await render(",b"""      if (req.headers['x-cut-async']==='1') return jobs.submit(form,res);
      const video = await render(""")
assets[server.name]=src
for data in [client,*assets.values()]:
 subprocess.run(['node-22','--check','-'],input=data,check=True)
backup=Path(tempfile.mkdtemp(prefix='v5-cut-jobs-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
for name in assets:
 if (app/name).exists():(backup/name).write_bytes((app/name).read_bytes())
def restart():
 subprocess.run(['systemctl','restart','xj-v5-a-cut-04'],check=True)
 for i in range(15):
  try:
   if read(''):return
  except Exception:pass
  time.sleep(.4)
 raise RuntimeError()
try:
 for name,data in assets.items():write(app/name,data)
 write(web/target,client)
 restart()
 assert read(target)==client
 write(index,html)
 assert read('')==html
except:
 write(index,old)
 for name in assets:
  if (backup/name).exists():write(app/name,(backup/name).read_bytes())
 restart()
 sys.exit(39)
PY

