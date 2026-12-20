#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import os,re,json,subprocess
from pathlib import Path
p=Path('/var/lib/xj-cloud-release-intake/pr122-locale21-5126854d110f/full.conf')
r=subprocess.run(['/usr/sbin/nginx','-t','-c',str(p)],capture_output=True,text=True)
msg=r.stderr.splitlines()[0]
m=re.search(r'(?:directive|location|parameter|string|variable) "[a-zA-Z0-9_/. $-]+"',msg)
safe=(re.sub(r' in /.*','',msg).split('[emerg] ')[-1]) if m else next((x for x in ('unexpected','conflicting','duplicate','invalid','too long','could not','permission') if x in msg),'other')
fd=os.open('/tmp/pr122-locale21-5126854d110f-config.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o644)
with os.fdopen(fd,'w') as f:
 os.fchmod(fd,0o644)
 f.write(json.dumps(dict(stage='checked',state='nginx',status=[r.returncode,safe[:140]]))+'\n')
PY
