#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 - <<'PY'
import base64,hashlib,json,os,re,shutil,subprocess,tempfile,zlib,fcntl,time,sys
from pathlib import Path
base=Path('/opt/xj-video-settings/video-generic-6c94b808')
web=Path('/var/www/xuanjun-video-studio-v5/video-studio/v5-20261204')
drop=Path('/etc/systemd/system/xj-video-settings.service.d/70-session-only.conf')
files={"v5-service-entry-6c94b808.js":["6c94b8081eb5c7748557be64274d1b450862c2c92b3c3e1882c076c2dca00b30","ce704d83bee51ccfc15846495c50a77d28a1819d408f99bbabebb2bb65722b1c"],"connection-slots.cjs":["f1f4b19e66b4cbe598f6f640caf7ba225abd15fca7d6548dc680a465caed7e7e","8cd2a70747a713b216da62de0c6bb95d5668a2d4ede246a6519524d77f300376"],"connection-session-actions.cjs":["4d7452a637c767a5d198a07d5c65d801aa63960402d34599d2374fc1fa1bde57","45fc32cff2a30d82c1d08266913a13b1629959d129e07085732f485d16430cc6"]}
patch=zlib.decompress(base64.b64decode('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')).decode()
sha=lambda x:hashlib.sha256(x).hexdigest()
def run(*args,timeout=60):
 return subprocess.check_output(args,stderr=subprocess.STDOUT,timeout=timeout)
def write(path,data):
 with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as out:
  out.write(data)
  os.fchmod(out.fileno(),0o644)
 os.replace(out.name,path)
def require(ok,msg):
 if not ok:raise RuntimeError(msg)
manifest='four-slot-ingress.manifest.json'
oldpin='553f511c24689a2ac51120c3831e7fd306b9f1e2fe21a5e6d51d05a514133291'
oldjs='v5-service-entry-6c94b808.js'
newjs='v5-service-entry-'+files[oldjs][1][:8]+'.js'
target=base.with_name('video-generic-reveal-v2-'+files[oldjs][1][:8])
stage=11
sys.excepthook=lambda *_:os._exit(stage)
with open('/var/lock/xj-v5-generic-reveal.lock','w') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 original=drop.read_bytes()
 html=(web/'index.html').read_bytes()
 if str(target).encode() in original and newjs.encode() in html:
  require(sha((web/newjs).read_bytes())==files[oldjs][1],'drift')
  raise SystemExit
 require(str(base).encode()+b'/four-slot-fd.cjs serve '+oldpin.encode() in original,'startup')
 require(html.count(oldjs.encode())==1 and sha((base/manifest).read_bytes())==oldpin,'manifest')
 with tempfile.TemporaryDirectory(prefix='v5-reveal-') as tmp:
  tmp=Path(tmp)
  stage=12
  for name,(old,new) in files.items():
   source=(web if name==oldjs else base)/name
   data=source.read_bytes()
   require(sha(data)==old,'preimage differs: '+name)
   (tmp/name).write_bytes(data.replace(b'\r\n',b'\n'))
  stage=13
  for part in patch.split('diff --git ')[1:]:
   name=part.splitlines()[0].split()[-1].split('/')[-1]
   p=tmp/name
   lines=p.read_text().splitlines(keepends=True)
   hunks=re.split(r'^@@ -(\d+)(?:,(\d+))? \+[^\n]+\n',part,flags=re.M)
   for i in reversed(range(1,len(hunks),3)):
    count=int(hunks[i+1] or 1)
    start=int(hunks[i])-(1 if count else 0)
    changes=hunks[i+2].splitlines(keepends=True)
    lines[start:start+count]=[x[1:] for x in changes if x.startswith('+')]
   p.write_text(''.join(lines))
  for name,(old,new) in files.items():
   require(sha((tmp/name).read_bytes())==new,'result differs: '+name)
   run('/usr/bin/node-22','--check',str(tmp/name))
  require(not target.exists(),'candidate path exists')
  stage=14
  backup=Path(tempfile.mkdtemp(prefix='v5-generic-reveal.',dir='/var/backups'))
  (backup/'startup.conf').write_bytes(original)
  (backup/'index.html').write_bytes(html)
  shutil.copytree(base,target,symlinks=True)
  m=json.loads((base/manifest).read_bytes())
  for member in m['members']:
   name=member['name']
   if name in files:
    data=(tmp/name).read_bytes()
    write(target/name,data)
    member['sha256']=sha(data)
    member['bytes']=len(data)
  output=(json.dumps(m,separators=(',',':'))+'\n').encode()
  write(target/manifest,output)
  run('/usr/bin/node-22',str(target/'four-slot-fd.cjs'),'verify',sha(output))
  startup=original.replace(str(base).encode(),str(target).encode()).replace(oldpin.encode(),sha(output).encode())
  try:
   stage=15
   write(drop,startup)
   run('/usr/bin/systemctl','daemon-reload')
   run('/usr/bin/systemctl','restart','xj-video-settings.service')
   for attempt in range(12):
    try:
     data=run('/usr/bin/curl','--unix-socket','/run/xj-video-settings/settings.sock','-fsS','--max-time','2','http://localhost/__xj_video_settings_health',timeout=3)
     if json.loads(data).get('status')=='READY_PRIVATE':break
    except (subprocess.SubprocessError,ValueError):pass
    time.sleep(1)
   else:raise RuntimeError('new backend not healthy')
   stage=16
   write(web/newjs,(tmp/oldjs).read_bytes())
   write(web/'index.html',html.replace(oldjs.encode(),newjs.encode()))
   u='https://xuanjunai.xin/video-studio/v5-20261204/'
   require(sha(run('/usr/bin/curl','-fsS','--max-time','10','--resolve','xuanjunai.xin:443:127.0.0.1',u+newjs))==files[oldjs][1],'published asset mismatch')
  except Exception:
   write(web/'index.html',html)
   write(drop,original)
   run('/usr/bin/systemctl','daemon-reload')
   run('/usr/bin/systemctl','restart','xj-video-settings.service')
   raise
PY
