#!/bin/sh
set -eu
python3 -I - <<'PY'
import hashlib
from pathlib import Path
import subprocess
import sys

release = 'pr122-orbit-transfer-9bfc79d2a7138220'
receipt = Path('/var/lib/xj-cloud-release-intake') / release
config = Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before, after = [(receipt / part).read_bytes() for part in ('before', 'after')]
if hashlib.sha256(after).hexdigest() != (receipt/'ok').read_text():
    sys.exit(44)
current = config.read_bytes()
if current == before:
    checks = {
      '/global-orbit/':'42bca4cd793a7647112612b005ba306f369a019f70e93ef26e8ffdcddbfdeecd',
      '/global-orbit/orbit-e799.js':'b825754f5cf38e1777512314a42caa78c5649fab15a66818ee462bf32e7d141a',
    }
    for route, digest in checks.items():
        body = subprocess.check_output([
            '/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1',
            '-fsS','--max-time','12','https://xuanjunai.xin'+route,
        ])
        if hashlib.sha256(body).hexdigest() != digest:
            sys.exit(45)
    print('ORBIT_TRANSFER_BEFORE_VERIFIED')
elif current == after:
    sys.exit(46)
else:
    sys.exit(47)
PY
