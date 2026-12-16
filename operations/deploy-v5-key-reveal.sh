#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 - <<'PY'
import base64,hashlib,json,os,re,shutil,subprocess,tempfile,zlib,fcntl,time
from pathlib import Path
base=Path('/opt/xj-video-settings/video-generic-6c94b808')
web=Path('/var/www/xuanjun-video-studio-v5/video-studio/v5-20261204')
drop=Path('/etc/systemd/system/xj-video-settings.service.d/70-session-only.conf')
files={"v5-service-entry-6c94b808.js":["6c94b8081eb5c7748557be64274d1b450862c2c92b3c3e1882c076c2dca00b30","ce704d83bee51ccfc15846495c50a77d28a1819d408f99bbabebb2bb65722b1c"],"connection-session-actions.cjs":["4d7452a637c767a5d198a07d5c65d801aa63960402d34599d2374fc1fa1bde57","45fc32cff2a30d82c1d08266913a13b1629959d129e07085732f485d16430cc6"],"connection-slots.cjs":["f1f4b19e66b4cbe598f6f640caf7ba225abd15fca7d6548dc680a465caed7e7e","8cd2a70747a713b216da62de0c6bb95d5668a2d4ede246a6519524d77f300376"]}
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
target=base.with_name('video-generic-reveal-'+files[oldjs][1][:8])
with open('/var/lock/xj-v5-generic-reveal.lock','w') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 original=drop.read_bytes()
 html=(web/'index.html').read_bytes()
 if str(target).encode() in original and newjs.encode() in html:
  require(sha((web/newjs).read_bytes())==files[oldjs][1],'published script drift')
  print('V5_REVEAL_ALREADY_LIVE',newjs)
  raise SystemExit
 require(str(base).encode()+b'/four-slot-fd.cjs serve '+oldpin.encode() in original,'live startup changed')
 require(html.count(oldjs.encode())==1 and sha((base/manifest).read_bytes())==oldpin,'live asset or manifest changed')
 with tempfile.TemporaryDirectory(prefix='v5-reveal-') as tmp:
  tmp=Path(tmp)
  for name,(old,new) in files.items():
   source=(web if name==oldjs else base)/name
   data=source.read_bytes()
   require(sha(data)==old,'preimage differs: '+name)
   (tmp/name).write_bytes(data.replace(b'\r\n',b'\n'))
  (tmp/'update.patch').write_text(patch)
  run('/usr/bin/patch','--batch','--fuzz=0','-p2','-d',str(tmp),'-i',str(tmp/'update.patch'))
  for name,(old,new) in files.items():
   require(sha((tmp/name).read_bytes())==new,'result differs: '+name)
   run('/usr/bin/node-22','--check',str(tmp/name))
  require(not target.exists(),'candidate path exists')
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
  print('V5_REVEAL_LIVE',newjs,sha(output),backup)
PY
