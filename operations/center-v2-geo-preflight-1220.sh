#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import io,json,zipfile,os,hashlib,re,pwd,subprocess
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-81cd446f3c154fc00c06b796d5fe4ee49300ffdc94c80f6b1b9fd3320f7ebb01.zip')
assert p.resolve()==p and p.is_file() and p.stat().st_size==45973
data=p.read_bytes()
assert hashlib.sha256(data).hexdigest()=='81cd446f3c154fc00c06b796d5fe4ee49300ffdc94c80f6b1b9fd3320f7ebb01'
with zipfile.ZipFile(io.BytesIO(data)) as z:
 body=z.read('geo-site-v2-preflight.sh')
assert hashlib.sha256(body).hexdigest()=='7c8c9728c4c4cffb967e60088179ec27c28a52a496b7eb67b8fcf2fb5b6f6166'
r=subprocess.run(['/bin/bash','-s'],input=body,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
match=re.fullmatch(rb'GEO_SITE preflight (?:STOP )?([a-zA-Z_]{2,42})',r.stdout.strip())
code=match[1].decode() if match else 'NO_CODE'
d={'code':code,'ok':r.returncode==0}
fd=os.open('/tmp/xj-sh-capacity-geopre2-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
assert r.returncode==0 and code=='PREPARED'
PY
