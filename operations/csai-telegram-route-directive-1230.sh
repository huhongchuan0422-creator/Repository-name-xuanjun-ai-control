#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,subprocess
def output(args):
    return subprocess.run(args,capture_output=True,text=True,check=True,timeout=12).stdout
data=output(['nginx','-T'])
services=output(['systemctl','list-units','--type=service','--state=running','--no-legend','--plain'])
independent=any(re.search(r'(?i)^[^ ]*(feishu|lark)[^ ]*[.]service ',line) for line in services.splitlines())
starts=list(re.finditer(r'(?m)^\s*location\s+([^{}\n]+)\{',data))
directives=set()
for match in starts:
    if 'telegram' not in match[1].lower():
        continue
    depth,end=1,match.end()
    while end<len(data) and depth:
        depth += (data[end]=='{')-(data[end]=='}')
        end+=1
    body=data[match.end():end-1]
    directives.update(re.findall(r'(?:^|[;{}\n])\s*(proxy_pass|return|rewrite|try_files|fastcgi_pass|uwsgi_pass|grpc_pass|include|alias|root|auth_request)\b',body))
flag=[any('telegram' in m[1].lower() for m in starts), 'proxy_pass' in directives, 'return' in directives, 'rewrite' in directives, 'include' in directives, bool(directives & {'fastcgi_pass','uwsgi_pass','grpc_pass'}), independent]
raise SystemExit(80+sum(1<<i for i,value in enumerate(flag) if value))
PY
