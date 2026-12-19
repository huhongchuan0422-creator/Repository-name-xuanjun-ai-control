#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
import re
d={}
for unit in ['center','delivery']:
 service='xuanjun-customer-'+unit+'.service'
 argv=subprocess.check_output(['systemctl','show','-p','ExecStart','--value',service]).decode()
 paths=[P(x) for x in re.findall(r' (/(?:usr/local/lib|opt|usr/local/libexec|usr/local/sbin|usr/local/bin)/[a-zA-Z0-9_/.-]+\.py)(?=[ ;])',argv) if '..' not in x]
 d[unit+'_count']=len(paths)
 for p in paths[:2]:
  if not p.is_file() or p.resolve()!=p or p.stat().st_uid or p.stat().st_size>50000:continue
  b=p.read_bytes()
  if b'CREDENTIAL_BOUNDARY' in b and b'def map_mail(' in b:
   d[unit+'_file']=str(p)
   d[unit+'_sha']=sha(b)
   d[unit+'_same']=sha(b)=='e01ab2d322224ed1720f50de1dcb217cbdb2c7668f33d4ec0290f2c918879024'
   d[unit+'_strict']=b"require(config['deployment_profile']=='OFFICIAL_LOGIN_ONLY_V1')" in b
 logs=subprocess.run(['journalctl','-u',service,'--since','-20 min','--no-pager','-o','cat','-n','3000'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL).stdout
 d[unit+'_denied']=sorted(set(int(x) for x in re.findall(rb'CRM1533_CREDENTIAL_REJECTED RuntimeError (\d{1,4})',logs)))[:6]
fd=os.open('/tmp/xj-sh-capacity-geobridge1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY