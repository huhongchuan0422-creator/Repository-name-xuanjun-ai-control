#!/usr/bin/bash
set -eu
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,subprocess,tempfile,hashlib,time
from pathlib import Path
app=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf')
root=app/'preview'
index=root/'index.html'
server=app/'serve-preview.cjs'
frames=root/'cut-frames.js'
sha=lambda b:hashlib.sha256(b).hexdigest()
old=index.read_bytes()
src=server.read_bytes()
js=frames.read_bytes()
if sha(old)!='07a3cfe9469f8797a39b8e7cbd20cc6e775c2564b0790d73374cb90a446dfc14':sys.exit(31)
if sha(src)!='a20134014755ece52a9d8a4ef419c8bf86148ebab7d2b556ddf22788976c16b1':sys.exit(32)
if sha(js)!='de3090c9f0c2f78969493cb9b7d00dc4bcad0b4c8f464aff2d8b1d1da4890dbb':sys.exit(33)
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(name):
 return subprocess.check_output(['curl','--max-time','3','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+name])
def swap(s,a,b):
 assert s.count(a)==1
 return s.replace(a,b)
new=swap(src,b"if (req.method === 'GET' && moviePaths.has(url.pathname)) {",b"""if (['GET','POST'].includes(req.method) && moviePaths.has(url.pathname)) {
    if (req.method === 'POST' && req.headers.origin !== origin) return res.writeHead(403).end();
""")
new=swap(new,b"      return res.writeHead(200, { 'Content-Type': 'video/mp4'",b"""      if (req.method === 'POST') {
        const shots = await require('./detect.cjs')(stdout);
        return res.writeHead(200, {'Content-Type':'application/json','Cache-Control':'no-store',
          'X-Source-Url':source,'X-Source-Bytes':stdout.length,'X-Source-Sha256':digest}).end(JSON.stringify(shots));
      }
      return res.writeHead(200, { 'Content-Type': 'video/mp4'""")
client=swap(js,b'      const response = await fetch(relay ? "." + address.pathname : source, {',"""
      if (relay) {
        progress('正在读取原片并识别镜头…');
        const response = await fetch('.' + address.pathname, {method:'POST',body:'1'});
        if (!response.ok) throw new Error('读取原片或识别镜头失败，请重试。');
        return response.json();
      }
      const response = await fetch(source, {""".encode())
for code in (new,client): subprocess.run(['node-22','--check','-'],input=code,check=True)
name='cut-frames-'+sha(client)[:8]+'.js'
html=swap(old,b'cut-frames.js',name.encode())
backup=Path(tempfile.mkdtemp(prefix='v5-cut-source-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
(backup/'serve-preview.cjs').write_bytes(src)
write(root/name,client)
def restart():
 subprocess.run(['systemctl','restart','xj-v5-a-cut-04'],check=True)
 for i in range(15):
  try:
   if read(name)==client:return
  except Exception:pass
  time.sleep(.4)
 raise RuntimeError()
try:
 write(server,new)
 restart()
 write(index,html)
 if read('')!=html:raise RuntimeError()
except:
 write(index,old)
 write(server,src)
 restart()
 sys.exit(39)
PY

