#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,socket,struct,subprocess
from pathlib import Path
main=int(subprocess.check_output(['systemctl','show','-p','MainPID','--value','xuanjun-customer-center.service']))
s=socket.socket(socket.AF_UNIX);s.settimeout(3)
s.connect('/run/xuanjun-customer-api/enterprise.sock')
pid,uid,gid=struct.unpack('3i',s.getsockopt(socket.SOL_SOCKET,socket.SO_PEERCRED,12))
s.close()
p=Path('/proc')/str(pid)
flags=int(pid==main)
env=(p/'environ').read_bytes().split(b'\0')
cred=[x.split(b'=',1)[1] for x in env if x.startswith(b'CREDENTIALS_DIRECTORY=')]
if len(cred)==1:
 flags|=2
 folder=Path(os.fsdecode(cred[0]))
 if folder==Path('/run/credentials/xuanjun-customer-center.service'):flags|=4
 if folder.is_absolute() and (p/'root'/str(folder).lstrip('/')/'enterprise-wechat-wallet.json').is_file():flags|=8
if b'/usr/local/lib/xuanjun-customer-center/boot.py' in (p/'cmdline').read_bytes():flags|=16
if uid==986:flags|=32
raise SystemExit(110+flags)
PY
