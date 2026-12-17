#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import re,sys
roots=[Path('/etc/xj-shanghai-registered-publish'),Path('/var/lib/xuanjun-project-publish/shanghai-registered')]
terms=[b'767465c52e689f5e2c4d17135b15cebccc5e9f7e16891c181ee224796158ac1a',b'78855b1435951b01684d8f45df9bb59b5c7b72cde61b1f49b2ca8e629e884d19']
found=0
for root in roots:
    if not root.is_dir(): sys.exit(24)
    for f in root.rglob('*'):
        if f.is_symlink() or not f.is_file() or f.stat().st_size>1000000: continue
        raw=f.read_bytes().lower()
        for i,t in enumerate(terms):
            if t in raw: found |= 1<<i
sys.exit(20+found)
PY
