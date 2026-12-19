#!/usr/bin/bash
set -euo pipefail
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
if sha(old)!='c4befc21e2c16414400b408e96cda87d8fe734a276f0852e9b87a68d4d4c4ac6':sys.exit(31)
digest='6cf0c8cb3581245722e0be2999f7b0cfa9643dcc0ae0f6b9e960ad7bb41215f1'
raw=Path('/srv/xj-shanghai-publish/registered-incoming/ops-'+digest+'.zip').read_bytes()
if sha(raw)!=digest:sys.exit(32)
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(b)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
def read(n):
 return subprocess.check_output(['curl','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'+n])
files={}
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 for f in z.infolist():
  p=Path(f.filename)
  if f.is_dir():continue
  assert not p.is_absolute() and '..' not in p.parts and p.suffix in ('.js','.cjs','.html','.css')
  files[str(p)]=z.read(f)
html=files.pop('preview/index.html')
assert sha(html)=='2cfbdbee8835044a839db775728423dad02c71f57ab99e28e67fc65dc79bda88'
src=server.read_bytes()
marker=b'  const url = new URL(req.url, origin);'
if src.count(marker)!=1:sys.exit(33)
src=src.replace(marker,marker+b"""
  if (req.method === 'POST' && ['/voice-transcription','/voice-narration'].includes(req.url)) {
    if(req.headers.origin!==origin) return res.writeHead(403).end();
    const size=Number(req.headers['content-length']);
    if(!Number.isSafeInteger(size)||size<=0||size>limit) return res.writeHead(413).end();
    return require('./voice/routes.js')(req,res,transport);
  }""")
src=b"process.env.FONTCONFIG_FILE='/opt/xj-v5-render-fontconfig/fonts.conf';\n"+src
files['serve-preview.cjs']=src
if not Path('/opt/xj-v5-render-fontconfig/fonts.conf').is_file():sys.exit(34)
for name,data in files.items():
 if name.endswith('js'):subprocess.run(['node-22','--check','-'],input=data,check=True)
backup=Path(tempfile.mkdtemp(prefix='v5-a-narration-',dir='/var/backups'))
(backup/'index.html').write_bytes(old)
for name in files:
 if (app/name).exists():
  (backup/name).parent.mkdir(exist_ok=True,parents=True)
  (backup/name).write_bytes((app/name).read_bytes())
def restart():
 subprocess.run(['systemctl','restart','xj-v5-a-cut-04'],check=True)
 for i in range(20):
  try:
   if read(''):return
  except Exception:pass
  time.sleep(.35)
 raise RuntimeError()
try:
 (app/'voice').mkdir(mode=0o755,exist_ok=True)
 (app/'voice').chmod(0o755)
 for name,data in files.items():write(app/name,data)
 subprocess.run(['node-22','-e',"require('./jobs.cjs');require('./detect.cjs');require('./voice/routes.js')"],cwd=app,check=True)
 restart()
 for name,data in files.items():
  if name.startswith('preview/'):
   assert read(Path(name).name)==data
 assert index.read_bytes()==old
 write(index,html)
 assert read('')==html
except:
 write(index,old)
 for name in files:
  if (backup/name).exists():write(app/name,(backup/name).read_bytes())
 restart()
 sys.exit(39)
PY

