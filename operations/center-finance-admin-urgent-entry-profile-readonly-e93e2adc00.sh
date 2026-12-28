#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import json
import re
import subprocess
from pathlib import Path

config=Path('/etc/xuanjun-customer-center/config.json')
if not config.is_file() or config.stat().st_size>2*1024*1024:
    raise SystemExit(71)
profile=json.loads(config.read_bytes()).get('deployment_profile','FULL')
profiles={'FULL':1, 'ACCOUNT_GEO_TRIAL_V1':2}
if profile not in profiles:
    raise SystemExit(72)

root=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
seen=set()
def read(path):
    if path in seen or len(seen)>48 or path.resolve()!=path or not path.is_file():
        raise SystemExit(73)
    seen.add(path)
    if path.stat().st_size>2*1024*1024:
        raise SystemExit(73)
    result=[]
    for text in path.read_text(encoding='utf-8').splitlines():
        line=text.split('#',1)[0].strip()
        include=re.fullmatch(r'include\s+(/etc/nginx/(?:snippets|conf[.]d|includes)/[A-Za-z0-9_./-]+[.]conf);',line)
        if include and '..' not in include[1]:
            result.append(read(Path(include[1])))
        elif line.startswith(('location ','proxy_pass ','server_name ')) or '}' in line:
            result.append(line)
    return '\n'.join(result)

paths=read(root)
if not re.search(r'server_name\s+[^;]*\bxuanjunai[.]xin\b',paths):
    raise SystemExit(74)
target='/customer/center/api/enterprise_login_help'
routes=[]
for m in re.finditer(r'location\s+([^{}]+)\{([^{}]*)\}',paths):
    rule,body=m.groups()
    rule=rule.strip()
    if rule.startswith('=') and rule[1:].strip()==target:
        routes.append(body)
    elif rule.startswith(('~ ','~* ')):
        pattern=rule.split(None,1)[1].strip('"')
        try:
            if re.search(pattern,target,re.I if rule.startswith('~*') else 0):
                routes.append(body)
        except re.error:
            raise SystemExit(75) from None
if len(routes)>1:
    raise SystemExit(76)
route=0
if routes:
    proxy=re.findall(r'proxy_pass\s+http://unix:(/run/[a-zA-Z0-9._/-]+)\s*;',routes[0])
    if len(proxy)!=1:
        raise SystemExit(77)
    route=1 if 'enterprise' in proxy[0] else 2
else:
    possible=[]
    for m in re.finditer(r'location\s+(?:\^~\s+)?(/[^\s{}]*)\s*\{([^{}]*)\}',paths):
        prefix,body=m.groups()
        if target.startswith(prefix):
            possible.append((prefix,body))
    if not possible:
        probe=subprocess.run(
            ['/usr/bin/curl','-q','--noproxy','*','--max-time','5','--max-filesize','2048',
             '--resolve','xuanjunai.xin:443:127.0.0.1','-sS',
             'https://xuanjunai.xin'+target], capture_output=True, timeout=7,
        )
        if probe.returncode==0 and len(probe.stdout)<=2048:
            try:
                failure=json.loads(probe.stdout)
            except (UnicodeError,ValueError):
                failure={}
            if isinstance(failure,dict) and failure.get('error')=='INVALID_CLIENT_ROUTE':
                route=1
            elif isinstance(failure,dict) and isinstance(failure.get('error'),str):
                route=2
    else:
        _,body=max(possible,key=lambda pair:len(pair[0]))
        proxy=re.findall(r'proxy_pass\s+http://unix:(/run/[a-zA-Z0-9._/-]+)\s*;',body)
        if len(proxy)==1:
            route=1 if 'enterprise' in proxy[0] else 2
raise SystemExit(80+4*profiles[profile]+route)
PY
