#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import os,hashlib,json
from pathlib import Path
job='pr122-locale21-ab0a75ab7983'
p=Path('/var/lib/xj-cloud-release-intake')/job
h=hashlib.sha256(Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_bytes()).hexdigest()
assert h==(p/'verified').read_text()
fd=os.open('/tmp/'+job+'-active.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as out:out.write(json.dumps({'stage':'checked','state':'verified','current':h,'status':{'catalog':True}})+'\n')
PY
