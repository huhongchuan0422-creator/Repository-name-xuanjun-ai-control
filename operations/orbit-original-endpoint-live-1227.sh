#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import subprocess,json
from pathlib import Path
v=0
for i,path in enumerate(['/api/public/task-center/overview/v1','/api/public/task-center/points/v1','/global-orbit/']):
 b=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','--max-time','8','-w','%{http_code}','https://xuanjunai.xin'+path])
 status=int(b[-3:])
 if i==0 and status==200:
  try:
   d=json.loads(b[:-3]);v|=int(d.get('coverageVerified') is True and d.get('scope')=='full-task-center')*64
  except Exception:pass
 v|={200:1,404:2,503:3}.get(status,0)<<(i*2)
raise SystemExit(70+v)
PY