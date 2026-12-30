#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import urllib.request, urllib.error
def check(path):
    try:
        with urllib.request.urlopen('https://xuanjunai.xin'+path,timeout=9) as response:
            return response.status
    except urllib.error.HTTPError as error:
        return error.code
    except (OSError,ValueError):
        return 0
tiktok=check('/integrations/tiktok/status')
x=check('/integrations/x/status')
flags=[tiktok==200,tiktok in (401,403),tiktok==404,x==200,x in (401,403),x==404,tiktok>=500 or x>=500]
raise SystemExit(80+sum(1<<i for i,v in enumerate(flags) if v))
PY
