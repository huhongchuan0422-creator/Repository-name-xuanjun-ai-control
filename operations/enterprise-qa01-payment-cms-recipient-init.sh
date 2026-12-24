#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import os, pwd, stat, subprocess
from pathlib import Path

root = Path('/var/lib/xj-enterprise-wechat-intake')
writer = pwd.getpwuid(988)
if writer.pw_name != 'xj-shanghai-publish':
    raise SystemExit(41)
if root.exists() or root.is_symlink():
    entry = root.lstat()
    if not stat.S_ISDIR(entry.st_mode) or entry.st_uid != 0 or entry.st_gid != writer.pw_gid or stat.S_IMODE(entry.st_mode) != 0o750:
        raise SystemExit(42)
else:
    root.mkdir(mode=0o750)
    os.chown(root, 0, writer.pw_gid)
    root.chmod(0o750)
for name, uid, gid, mode in (
    ('sealed', writer.pw_uid, writer.pw_gid, 0o700),
    ('recipient', 0, 0, 0o700),
):
    path = root / name
    if not path.exists() and not path.is_symlink():
        path.mkdir()
        os.chown(path, uid, gid)
        path.chmod(mode)
    entry = path.lstat()
    if not stat.S_ISDIR(entry.st_mode) or (entry.st_uid, entry.st_gid, stat.S_IMODE(entry.st_mode)) != (uid, gid, mode):
        raise SystemExit(43)

private = root / 'recipient/key.pem'
public = root / 'recipient.pem'
if not os.path.lexists(private) and not os.path.lexists(public):
    temp = root / 'recipient/certificate.pem'
    try:
        subprocess.run(
            ['/usr/bin/openssl','req','-x509','-newkey','rsa:3072','-nodes',
             '-subj','/CN=Xuanjun Shanghai Enterprise Payment Intake','-days','365',
             '-keyout',str(private),'-out',str(temp)],
            stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=20,
        )
        private.chmod(0o600)
        temp.chmod(0o644)
        os.replace(temp,public)
    except BaseException:
        private.unlink(missing_ok=True)
        temp.unlink(missing_ok=True)
        raise
for path, mode in ((private,0o600),(public,0o644)):
    entry = path.lstat()
    if not stat.S_ISREG(entry.st_mode) or entry.st_uid != 0 or stat.S_IMODE(entry.st_mode) != mode:
        raise SystemExit(44)
subprocess.run(['/usr/bin/openssl','x509','-in',str(public),'-noout','-checkend','86400'],
               check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
PY
