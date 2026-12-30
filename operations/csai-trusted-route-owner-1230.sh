#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,subprocess
def output(args):
    return subprocess.run(args,capture_output=True,text=True,check=True,timeout=12).stdout
data=output(['nginx','-T'])
services=output(['systemctl','list-units','--type=service','--state=running','--no-legend','--plain'])
independent=any(re.search(r'(?i)^[^ ]*(feishu|lark)[^ ]*[.]service ',line) for line in services.splitlines())
blocks=re.findall(r'(?m)^\s*location\s+([^{}\n]+)\{([^{}]{0,4000})\}',data)
def matches(pattern):
    return [body for loc,body in blocks if re.search(pattern,loc,re.I)]
tg=matches('telegram')
site=matches(r'/customer/center/')
targets=lambda rows: {v.strip() for body in rows for v in re.findall(r'proxy_pass\s+([^;]+);',body)}
a,b=targets(tg),targets(site)
flag=[bool(a),bool(a&b),bool(a-b),independent,bool(matches('feishu|lark')),bool(b),len(a)==1]
raise SystemExit(80+sum(1<<i for i,value in enumerate(flag) if value))
PY
