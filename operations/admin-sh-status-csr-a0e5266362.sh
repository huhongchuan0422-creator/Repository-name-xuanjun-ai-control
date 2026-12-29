#!/usr/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os, stat, subprocess, tempfile, fcntl
from pathlib import Path
if os.geteuid()!=0:raise SystemExit(31)
root=Path('/var/lib/xj-model-intake-pki')
root.mkdir(mode=0o700,exist_ok=True)
if root.resolve()!=root or not root.is_dir() or root.stat().st_uid or root.stat().st_mode&0o077:raise SystemExit(32)
fd=os.open(root,os.O_DIRECTORY|os.O_RDONLY|os.O_NOFOLLOW)
fcntl.flock(fd,fcntl.LOCK_EX)
dest=root/'sh-status-client-v1'
def ssl(*args):
 return subprocess.check_output(['/usr/bin/openssl',*args],env={'PATH':'/usr/bin:/bin'},stderr=subprocess.DEVNULL,timeout=15)
def verify(d):
 if d.is_symlink() or not d.is_dir() or d.stat().st_uid or d.stat().st_mode&0o077:raise SystemExit(33)
 k=d/'client.key'; c=d/'client.csr'
 for p in (k,c):
  f=p.lstat()
  if not stat.S_ISREG(f.st_mode) or f.st_uid or f.st_mode&0o077 or f.st_nlink!=1:raise SystemExit(34)
 ssl('req','-in',c,'-verify','-noout')
 if ssl('req','-in',c,'-pubkey','-noout')!=ssl('pkey','-in',k,'-pubout'):raise SystemExit(35)
 if b'CN=xj-model-intake-sh-status-client' not in ssl('req','-in',c,'-subject','-nameopt','RFC2253','-noout'):raise SystemExit(36)
if not os.path.lexists(dest):
 with tempfile.TemporaryDirectory(dir=root) as tmp:
  stage=Path(tmp)/'new'
  stage.mkdir(mode=0o700)
  ssl('req','-new','-newkey','ec','-pkeyopt','ec_paramgen_curve:prime256v1','-nodes','-sha256','-subj','/CN=xj-model-intake-sh-status-client','-addext','extendedKeyUsage=clientAuth','-addext','keyUsage=critical,digitalSignature','-keyout',stage/'client.key','-out',stage/'client.csr')
  verify(stage)
  os.rename(stage,dest)
verify(dest)
os.fsync(fd)
os.close(fd)
PY
