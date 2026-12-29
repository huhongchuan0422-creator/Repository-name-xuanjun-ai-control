#!/bin/bash
# Stage one digest-pinned, public upstream archive for the isolated check only.
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from hashlib import sha256
from pathlib import Path
from subprocess import run

probe = r"""
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
from pathlib import Path
from subprocess import run, DEVNULL, PIPE
from tempfile import TemporaryDirectory
import os, shutil, time

pin='5e71d014a798f154f0bf569f7b3b580b6506ddc3981fadbe8c7947c9bb8ea008'
source='https://github.com/openai/codex/releases/download/rust-v0.180.0/codex-x86_64-unknown-linux-musl.tar.gz'
size=127284127
root=Path('/var/lib/xj-native-qa-'+pin[:20])
root.mkdir(mode=0o700,exist_ok=True)
if root.resolve()!=root or root.stat().st_uid or root.stat().st_mode&0o077:raise SystemExit(61)
dest=root/pin
if dest.exists() or dest.is_symlink():
    if dest.is_symlink() or not dest.is_file() or dest.stat().st_size!=size or sha256(dest.read_bytes()).hexdigest()!=pin:raise SystemExit(62)
    raise SystemExit(0)
if shutil.disk_usage(root).free<2300*1024*1024:raise SystemExit(63)
until=time.monotonic()+450
with TemporaryDirectory(dir=root) as tmp:
    part=Path(tmp)/'archive'
    with part.open('xb') as out:
        out.truncate(size)
        def retrieve(start):
            stop=min(start+4194304,size)-1
            length=stop-start+1
            for _ in range(4):
                if time.monotonic()>until:return 80
                got=run(['/usr/bin/curl','-q','--silent','--fail','--location','--max-time','45',
                         '--connect-timeout','10','--proto','=https','--proto-redir','=https',
                         '--range',str(start)+'-'+str(stop),'--max-filesize',str(length),
                         '--output','-','--write-out','%{http_code}',source],stdout=PIPE,stderr=DEVNULL)
                if not got.returncode and len(got.stdout)==length+3 and got.stdout[-3:]==b'206':
                    if os.pwrite(out.fileno(),got.stdout[:-3],start)!=length:return 67
                    return 0
                if got.returncode==63:return 163
                time.sleep(2)
            return 100+min(got.returncode,99)
        with ThreadPoolExecutor(max_workers=4) as pool:
            for status in pool.map(retrieve,range(0,size,4194304)):
                if status:raise SystemExit(status)
        os.fsync(out.fileno())
    digest=sha256()
    with part.open('rb') as data:
        for b in iter(lambda:data.read(1048576),b''):digest.update(b)
    if digest.hexdigest()!=pin:raise SystemExit(65)
    os.link(part,dest)
"""

stamp=sha256(probe.encode()).hexdigest()
receipt=Path('/run/xj-probe-'+stamp)
if receipt.exists() or receipt.is_symlink():raise SystemExit(76)
runner="""
import os,sys
status=75
try:
    exec(compile(sys.argv[1],'isolated-fetch','exec'),{'__name__':'__main__'})
except SystemExit as result:
    status=int(result.code)
except Exception:
    status=75
else:
    status=0
with os.fdopen(os.open(sys.argv[2],os.O_EXCL|os.O_WRONLY|os.O_CREAT|os.O_NOFOLLOW,0o600),'w') as out:
    out.write(str(status))
raise SystemExit(status)
"""
args=['/usr/bin/systemd-run','--unit=xj-probe-'+stamp[:20],'--quiet','--collect',
      '--property=RuntimeMaxSec=525','--property=UMask=0077','--property=PrivateTmp=yes',
      '--property=ProtectHome=yes','--property=KillMode=control-group',
      '/usr/bin/python3','-IB','-c',runner,probe,str(receipt)]
if run(args,timeout=8).returncode:raise SystemExit(77)
PY
