#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import subprocess,hashlib,re
from pathlib import Path
v=0
p=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
b=p.read_text()
v+=int(b.count('location = /api/public/task-center/overview/v1 ')==1)
v+=2*int('/api/public/task-center/points/v1' not in b)
v+=4*int(b.count('location = /global-orbit/orbit-e799.js ')==1)
m=re.search(r'location = /global-orbit/orbit-e799\.js\s*\{([^{}]+)\}',b)
if m and 'alias ' in m[1]:v+=8
r=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','8','https://xuanjunai.xin/global-orbit/orbit-e799.js'])
v+=16*int(hashlib.sha256(r).hexdigest()=='c463d42ab623b1dafb174549d39ff8f55ed3c0dd710cd19510f85f514e446854')
v+=32*int('pr122-orbit-overview-v1/overview.json' in b)
v+=64*int(Path('/var/lib/xuanjun-pr122-site-hub/transaction.lock').is_file())
raise SystemExit(70+v)
PY