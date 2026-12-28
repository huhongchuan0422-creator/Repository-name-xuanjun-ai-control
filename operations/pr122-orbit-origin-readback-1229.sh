#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
"""No response bodies are exported. 128 plus bit flags.
1 exact location, 2 upstream, 4 alias, 8 fallback 503, 16 file,
32 same block as the original rollout, 64 the route uses the registered file.
"""
from pathlib import Path
import re,sys
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
old=Path('/var/lib/xj-cloud-release-intake/pr122-orbit-overview-v1/after')
data=Path('/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-overview-v1/overview.json')
def locations(path):
    if not path.is_file() or path.stat().st_size>2000000:return []
    source=path.read_text()
    return [m.group() for m in re.finditer(r'location\s+=\s+/api/public/task-center/overview/v1\s*\{(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*\}',source)]
rows=locations(conf)
if len(rows)!=1:sys.exit(128)
block=rows[0]
mask=1
if 'proxy_pass' in block:mask|=2
if 'alias ' in block:mask|=4
if re.search(r'return\s+503',block) and 'snapshot_unready' in block:mask|=8
if data.is_file():mask|=16
if block in locations(old):mask|=32
if str(data) in block:mask|=64
sys.exit(128+mask)
PY
