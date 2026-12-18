#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import fcntl, os, shutil, subprocess, tempfile, time
with open('/run/lock/nhww-fifth-workflow.lock','w') as lock:
 fcntl.flock(lock,fcntl.LOCK_EX)
 root=Path('/opt/nhww/current').resolve(strict=True)
 paths=['backend/case-notices.mjs','backend/server.mjs']
 markers=[b'NC_WECHAT_NOTICE_PARENT_REPLY',b"row.kind==='parent-reply'"]
 candidates=sorted(Path('/var/backups').glob('nhww-fifth-workflow-*'),key=lambda p:p.stat().st_mtime,reverse=True)
 for name, marker in zip(paths,markers):
  target=root/name
  if marker not in target.read_bytes():continue
  source=next((d/name for d in candidates if (d/name).is_file() and marker not in (d/name).read_bytes()),None)
  if source is None:raise SystemExit(51)
  info=target.stat()
  fd, path=tempfile.mkstemp(dir=target.parent,suffix='.mjs')
  os.close(fd)
  try:
   shutil.copyfile(source,path)
   os.chown(path,info.st_uid,info.st_gid)
   os.chmod(path,info.st_mode&0o777)
   subprocess.run(['node','--check',path],check=True)
   os.replace(path,target)
  finally:
   Path(path).unlink(missing_ok=True)
 subprocess.run(['systemctl','restart','nhww.service'],check=True,timeout=35)
 for _ in range(10):
  result=subprocess.run(['curl','-fsS','--max-time','4','--resolve','xuanjunai.xin:443:127.0.0.1','https://xuanjunai.xin/nhww/api/health'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  if result.returncode==0:break
  time.sleep(1)
 else:raise SystemExit(52)
 print('NHWW_RECOVERED')
PY
