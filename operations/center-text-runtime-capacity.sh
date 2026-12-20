#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import os,platform,shutil,sys
if platform.machine()!='x86_64':raise SystemExit(31)
if sys.version_info<(3,10):raise SystemExit(32)
if shutil.disk_usage('/var/lib').free<2*1024**3:raise SystemExit(33)
mem=next(int(l.split()[1]) for l in Path('/proc/meminfo').read_text().splitlines() if l.startswith('MemAvailable:'))
if mem<2*1024**2:raise SystemExit(34)
if tuple(map(int,platform.libc_ver()[1].split('.')[:2]))<(2,35):raise SystemExit(35)
print('WORKBENCH_CPU_RUNTIME_BASELINE_OK')
PY
