#!/usr/bin/bash
set -euo pipefail
exec 9>/run/xj-v5-a-cut-04.lock
flock -n 9
python3 - <<'PY'
import os,sys,subprocess,tempfile,hashlib,time
from pathlib import Path
app=Path('/opt/xj-v5-a-cut-04-21fb60aa944aca366ab17f6c2b2e49682900352656af77a5acf3ac4672d240bf')
p=app/'voice/audio.cjs'
old=p.read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(old)=='a767a8a504aa5bcdc592e556a03fcaa2c9b523ea98529c70daf032afc0639d6b'
new=old.replace(b"action==='transcribe'",b"action==='transcription'").replace(b"    const cues=JSON.parse",b"    if(action!=='narration')return res.writeHead(404).end();\n    const cues=JSON.parse")
assert sha(new)=='2ed3f58eb37c5b0b767ab6f4873efe5b3b916884c6b705fa0c6e371271233607'
subprocess.run(['node-22','--check','-'],input=new,check=True)
backup=Path(tempfile.mkdtemp(prefix='v5-voice-action-',dir='/var/backups'))
(backup/'audio.cjs').write_bytes(old)
def install(data):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
  f.write(data)
 os.chmod(f.name,0o644)
 os.replace(f.name,p)
 subprocess.run(['systemctl','restart','xj-v5-a-cut-04'],check=True)
 for i in range(20):
  try:
   html=subprocess.check_output(['curl','--max-time','3','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','https://xuanjunai.xin/video-studio/a-cut-04/'])
   if b'voice-ui-67d8f0c1.js' in html and p.read_bytes()==data:return
  except Exception:pass
  time.sleep(.4)
 raise RuntimeError()
try:install(new)
except:
 install(old)
 sys.exit(39)
PY

