#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,subprocess,fnmatch,shlex,urllib.request,urllib.error,json
from pathlib import Path
def output(args):
    return subprocess.run(args,capture_output=True,text=True,check=True,timeout=12).stdout
data=output(['nginx','-T'])
services=output(['systemctl','list-units','--type=service','--state=running','--no-legend','--plain'])
independent=any(re.search(r'(?i)^[^ ]*(feishu|lark)[^ ]*[.]service ',line) for line in services.splitlines())
starts=list(re.finditer(r'(?m)^\s*location\s+([^{}\n]+)\{',data))
files={}
parts=re.split(r'(?m)^# configuration file ([^:\n]+):\n',data)
for i in range(1,len(parts),2):
    files[parts[i]]=parts[i+1]
targets=set()
matched=set()
def inspect(body, seen):
    targets.update(v.strip() for v in re.findall(r'(?:^|[;{}\n])\s*proxy_pass\s+([^;]+);',body))
    for value in re.findall(r'(?:^|[;{}\n])\s*include\s+([^;]+);',body):
        words=shlex.split(value)
        if len(words)!=1:
            continue
        pattern=words[0] if words[0].startswith('/') else '/etc/nginx/'+words[0]
        for path,document in files.items():
            if path not in seen and fnmatch.fnmatchcase(path,pattern):
                seen.add(path)
                matched.add(path)
                inspect(document,seen)
directives=set()
for match in starts:
    if 'telegram' not in match[1].lower():
        continue
    depth,end=1,match.end()
    while end<len(data) and depth:
        depth += (data[end]=='{')-(data[end]=='}')
        end+=1
    body=data[match.end():end-1]
    inspect(body,set())
    directives.update(re.findall(r'(?:^|[;{}\n])\s*(proxy_pass|return|rewrite|try_files|fastcgi_pass|uwsgi_pass|grpc_pass|include|alias|root|auth_request)\b',body))
locations=output(['ss','-ltnp'])
center_pid=output(['systemctl','show','xuanjun-customer-center.service','-p','MainPID','--value']).strip()
ports={m[1] for v in targets if (m:=re.match(r'https?://(?:127\.0\.0\.1|localhost):([0-9]+)(?:/|$)',v))}
has_listener=any(any(re.search(r':'+port+r'\s',line) for port in ports) for line in locations.splitlines())
center_match=any(('pid='+center_pid+',') in line and any(re.search(r':'+port+r'\s',line) for port in ports) for line in locations.splitlines())
pids={m for line in locations.splitlines() if any(re.search(r':'+port+r'\s',line) for port in ports) for m in re.findall(r'pid=(\d+),',line)}
assert len(pids)==1
pid=pids.pop()
cgroup=Path('/proc',pid,'cgroup').read_text()
unit_names=re.findall(r'/([a-zA-Z0-9_.@-]+[.]service)(?:/|$)',cgroup,re.M)
unit=unit_names[-1].lower() if unit_names else ''
exe=Path('/proc',pid,'exe').resolve().name.lower()
args=Path('/proc',pid,'cmdline').read_bytes().decode(errors='replace').split(chr(0))
names={Path(arg).name.lower() for arg in args if re.fullmatch(r'(?:/[a-zA-Z0-9_.-]+){1,12}\.(?:js|cjs|mjs|py)',arg)}
assert len(pids)==0
local_path=any(path.endswith('/tokyo-proxy-settings.conf') for path in matched)
code=0
fields=set()
try:
    with urllib.request.urlopen('https://xuanjunai.xin/telegram-canary/status',timeout=8) as response:
        code=response.status
        raw=response.read(4097)
        if len(raw)<=4096 and 'application/json' in response.headers.get('Content-Type',''):
            data=json.loads(raw)
            if isinstance(data,dict):
                fields=set(data)
except urllib.error.HTTPError as error:
    code=error.code
except (OSError,ValueError):
    pass
flag=[local_path, code==200, code==404, code in (401,403), code>=500, bool(fields), bool(fields & {'status','ok','healthy'})]
raise SystemExit(80+sum(1<<i for i,value in enumerate(flag) if value))
PY
