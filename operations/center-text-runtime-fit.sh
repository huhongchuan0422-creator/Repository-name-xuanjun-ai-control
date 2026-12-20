#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import os,platform,shutil,sys
if platform.machine()!='x86_64':raise SystemExit(31)
if sys.version_info<(3,10):raise SystemExit(32)
mem=next(int(l.split()[1]) for l in Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:'))
free=lambda p:shutil.disk_usage(p).free//(1024*1024)
# Diagnostic result: tens report root free space by 250 MiB. Low bits report RAM/ABI.
disk=min(8,free('/var/lib')//250)
data=any(Path(p).is_mount() and free(p)>=2048 for p in ('/opt','/data','/srv'))
abi=tuple(map(int,platform.libc_ver()[1].split('.')[:2]))>=(2,35)
raise SystemExit(100+10*disk+4*data+2*abi+int(mem>=2*1024**2))
PY
