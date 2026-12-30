#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import urllib.request, urllib.error, urllib.parse, json, re
base='https://xuanjunai.xin'
def get(path):
    try:
        with urllib.request.urlopen(base+path,timeout=8) as r:
            return r.status,r.read(512000)
    except urllib.error.HTTPError as e:
        return e.code,b''
    except OSError:
        return 0,b''
result={n:get('/api/public/task-center/'+n+'/v1') for n in ('activity','issued','overview','points')}
page,html=get('/global-orbit/')
paths=[]
if page==200:
    for path in re.findall(rb'<script[^>]+src=["']([^"']+)',html):
        p=urllib.parse.urljoin('/global-orbit/',path.decode(errors='ignore'))
        if re.fullmatch(r'/global-orbit/[A-Za-z0-9_.-]+[.]js',p):
            paths.append(p)
guard=any(b'coverageVerified' in get(p)[1] for p in paths[:5])
bits=[result['activity'][0]==200,result['issued'][0]==200,result['overview'][0]==200,result['points'][0]==200,
      result['overview'][0]==503 and result['points'][0]==503,page==200,guard]
raise SystemExit(80+sum(1<<i for i,value in enumerate(bits) if value))
PY
