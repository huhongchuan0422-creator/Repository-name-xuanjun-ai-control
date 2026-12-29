#!/usr/bin/env bash
set -euo pipefail
exec 9>/run/lock/nhww-maintenance.lock
flock -n 9
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
/usr/bin/python3 - "$(readlink -e "/proc/$pid/exe")" <<'PY'
from pathlib import Path
import hashlib, os, re, subprocess, sys, tempfile, urllib.request

root = Path('/opt/nhww/current/public').resolve(strict=True)
js = root / 'live-scheme1.js'
before = js.read_text()
def replace_once(source, old, new):
    if source.count(old) != 1:
        raise SystemExit('PARENT_SMS_SOURCE_ANCHOR_MISMATCH')
    return source.replace(old, new, 1)

updated=replace_once(before,"  if(save.disabled)return;\n  save.disabled=true;\n  try{\n   const snapshot=await get(url+'/admin-actions');","""  if(save.disabled)return;
  save.disabled=true;
  save.textContent='正在发布并办结…';
  save.style.cssText='opacity:1;color:#fff;background:#79371d;cursor:wait';
  save.setAttribute('aria-busy','true');
  try{
   const snapshot=await get(url+'/admin-actions');""")
updated=replace_once(updated,"   location.reload();\n  }catch(error){status.textContent=error.message;save.disabled=false;}\n };\n}\nfunction projectAdministratorDelegate(c){","""   form.reset();
   E.dirty=false;deltaDirty=false;E.baseline=E.values();
   save.textContent='已发布并办结';
   location.reload();
  }catch(error){
   status.textContent=error.message;
   save.disabled=false;
   save.textContent='发布答复并办结';
   save.style.cssText='';
   save.removeAttribute('aria-busy');
  }
 };
}
function projectAdministratorDelegate(c){""")
raw = updated.encode()
version = hashlib.sha256(raw).hexdigest()[:16]
changes = {js: raw}
for name in ('index.html', 'parent.html', 'admin.html', 'teacher.html'):
    file = root / name
    if not file.is_file():
        continue
    original = file.read_bytes()
    edited,count = re.subn(rb'live-scheme1\.js\?v=NHWW-[a-fA-F0-9]+',
                           b'live-scheme1.js?v=NHWW-'+version.encode(), original)
    if count != 1:
        raise SystemExit('PARENT_SMS_HTML_REFERENCE_MISMATCH')
    changes[file] = edited
subprocess.run([sys.argv[1], '--check', '-'], input=raw, check=True)
saved={file: file.read_bytes() for file in changes}
def write(file, data):
    info=file.stat()
    fd,temp=tempfile.mkstemp(prefix='.parent-sms-', dir=file.parent)
    try:
        with os.fdopen(fd,'wb') as stream:
            os.fchmod(stream.fileno(),info.st_mode & 0o777)
            os.fchown(stream.fileno(),info.st_uid,info.st_gid)
            stream.write(data);stream.flush();os.fsync(stream.fileno())
        os.replace(temp,file)
    finally:
        if os.path.exists(temp):
            os.unlink(temp)
try:
    for file,data in changes.items():
        write(file,data)
    base='https://xuanjunai.xin/nhww/'
    for asset,expected in [('admin.html',version.encode()),('live-scheme1.js?v=NHWW-'+version,'正在发布并办结'.encode())]:
        with urllib.request.urlopen(urllib.request.Request(base+asset,headers={'Cache-Control':'no-cache'}),timeout=8) as response:
            if expected not in response.read():
                raise RuntimeError('PARENT_SMS_READBACK_FAILED')
except Exception:
    for file,data in saved.items():
        write(file,data)
    raise
print('Administrator reply button deployed: '+version)
PY
