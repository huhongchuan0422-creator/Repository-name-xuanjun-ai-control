#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import subprocess,re,sys
raw=subprocess.check_output(['nginx','-T'],stderr=subprocess.DEVNULL,text=True)
raw=re.sub(r'(?m)#.*$','',raw)
paths=re.findall(r'(?m)^\s*location\s+([^{}\n]{1,220})\{([^{}]*(?:\{[^{}]*\}[^{}]*)*)\}',raw)
found=[body for path,body in paths if re.search(r'^\s*(?:=\s*|\^~\s*)?/telegram-webhook',path)]
def match(p):
 return any(re.search(p,x) for x in found)
bits=[bool(found),match(r'\breturn\s+4\d\d\b'),match(r'\breturn\s+2\d\d\b'),match(r'\bproxy_pass\b'),match(r'\b(?:include|rewrite|try_files|error_page)\b'),match(r'\b(?:deny|internal)\b'),match(r'\b(?:fastcgi_pass|uwsgi_pass|grpc_pass|return\s+3\d\d)\b')]
sys.exit(60+sum(1<<i for i,v in enumerate(bits) if v))
PY
