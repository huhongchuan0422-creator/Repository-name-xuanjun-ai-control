#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import time,hashlib,os,subprocess,zipfile,io,stat
from pathlib import Path
digest='f03cbad3fb58498f5b07ad4c22756465886e04362be95a59fecebc3fcbe1a438'
zfile=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
def need(ok,rc):
 if not ok:raise SystemExit(rc)
need(zfile.resolve()==zfile and zfile.stat().st_size==4849,31)
raw=zfile.read_bytes()
need(hashlib.sha256(raw).hexdigest()==digest,32)
dest=Path('/usr/local/lib/xj-report-qa01')
unit=Path('/etc/systemd/system')
root=Path('/etc/xuanjun-report-qa01')
for file in [root/'tenant.sha256',root/'report.key']:
 need(file.resolve()==file and file.stat().st_uid==0 and stat.S_IMODE(file.stat().st_mode)==0o600,33)
need(dest.resolve()==dest and unit.resolve()==unit,34)
names=['enterprise_reports_out.py','report_service.py','xj-report-qa01.socket','xj-report-qa01.service']
with zipfile.ZipFile(io.BytesIO(raw)) as z:
 need(sorted(z.namelist())==sorted(names),35)
 blobs={(dest if n.endswith('.py') else unit)/n:z.read(n) for n in names}
for p,b in blobs.items():
 if p.suffix=='.py':compile(b,p.name,'exec')
 need(p.resolve()==p and (not p.exists() or (p.read_bytes()==b and p.stat().st_uid==0)),36)
def call(*a):
 return subprocess.run(a,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30).returncode==0
if not dest.exists():
 dest.mkdir(mode=0o755)
 os.chmod(dest,0o755)
need(dest.stat().st_uid==0 and stat.S_IMODE(dest.stat().st_mode)==0o755,37)
written=[]
try:
 for p,b in blobs.items():
  if not p.exists():
   with p.open('xb') as f:f.write(b)
   os.chmod(p,0o644)
   written.append(p)
 need(call('systemctl','daemon-reload'),38)
 need(call('systemctl','start',names[2]),39)
 need(call('systemctl','start',names[3]),40)
 time.sleep(3)
 need(call('systemctl','is-active','--quiet',names[3]),41)
 need(Path('/run/xj-report-qa01.sock').is_socket(),42)
 need(Path('/var/lib/xj-report-qa01/events.db').is_file(),43)
 need(call('systemctl','enable',names[2],names[3]),44)
except BaseException:
 if len(written)==4:
  call('systemctl','disable','--now',names[2],names[3])
  for p in written:
   if p.resolve()==p and p.read_bytes()==blobs[p]:p.unlink()
  call('systemctl','daemon-reload')
 raise
PY