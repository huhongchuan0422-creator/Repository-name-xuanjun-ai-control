#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import subprocess
origin='https://xuanjunai.xin'
checks=(('/',{200}),('/customer/center/',{200}),('/customer/center/management/',{303}))
seen=[]
for route,expected in checks:
    answer=subprocess.check_output(['/usr/bin/curl','-q','--noproxy','*','--max-time','8',
        '--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-o','/dev/null','-w','%{http_code}',
        '-H','Sec-Fetch-Dest: document',origin+route],timeout=10)
    seen.append(int(answer) in expected)
if not all(seen):
    raise SystemExit(130+sum(int(ok)<<i for i,ok in enumerate(seen)))
PY
