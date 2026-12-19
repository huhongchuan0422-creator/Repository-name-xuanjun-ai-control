#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import io,json,zipfile,os,hashlib,re,pwd,subprocess
p=Path('/srv/xj-shanghai-publish/registered-incoming/ops-7637f9d3ed405100bd3e8b51777b6779785f5ef3b0f95a27d235ee12e91d41ea.zip')
assert p.resolve()==p and p.is_file() and p.stat().st_size==30008
data=p.read_bytes()
assert hashlib.sha256(data).hexdigest()=='7637f9d3ed405100bd3e8b51777b6779785f5ef3b0f95a27d235ee12e91d41ea'
with zipfile.ZipFile(io.BytesIO(data)) as z:
 body=z.read('geo-site-rollback.sh')
assert hashlib.sha256(body).hexdigest()=='515c55d51fbfd13b6ebcac9e72378cbd9a066840c4030e6b56a086e7277c5c13'
vault=Path('/var/lib/xj-cloud-release-intake/center-account-8-1219/geo-site-bcee9666118fd21b')
assert json.loads((vault/'transaction.json').read_bytes())['phase'] in ('RESTORING','APPLYING','ROLLED_BACK')
mail='xuanjun-customer-delivery.service'
def prop(k):return subprocess.check_output(['systemctl','show','-p',k,'--value',mail]).strip()
if prop('ActiveState')==b'failed' and prop('MainPID')==b'0' and prop('ControlPID')==b'0':
 subprocess.run(['systemctl','stop','xuanjun-customer-delivery.timer'],check=True)
 if prop('ActiveState')==b'failed' and prop('MainPID')==b'0':
  subprocess.run(['systemctl','reset-failed',mail],check=True)
r=subprocess.run(['/bin/bash','-s'],input=body,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
match=re.fullmatch(rb'GEO_SITE rollback (?:STOP )?([a-zA-Z_]{2,42})',r.stdout.strip())
code=match[1].decode() if match else 'NO_CODE'
d={'code':code,'ok':r.returncode==0}
fd=os.open('/tmp/xj-sh-capacity-geoback1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
if r.returncode:subprocess.run(['systemctl','start','xuanjun-customer-delivery.timer'],check=False)
assert r.returncode==0 and code=='ROLLED_BACK'
PY
