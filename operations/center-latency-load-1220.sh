#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
r=P('/usr/local/lib/xuanjun-customer-center')
d={'root':r.is_dir() and r.resolve()==r,'lock':P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').is_file()}
for unit in ('center.service','delivery.service','delivery.timer'):
 d[unit]=subprocess.call(['systemctl','is-active','--quiet','xuanjun-customer-'+unit])==0
import time,collections
def scan():
 result={}
 for f in P('/proc').glob('[0-9]*/stat'):
  try:
   raw=f.read_text()
   name=raw.split('(',1)[1].rsplit(')',1)[0]
   if name not in ['nginx','python3','python','node','Runner.Listener','Runner.Worker','dotnet','git','openclaw','openclaw-gatewa','python3.11','systemd-journal','dnf','containerd','dockerd','kworker','sshd','aliyun-service','java','mysqld','redis-server','php-fpm','clamd','rsync','tar','gzip','zstd','curl','bash','rg','grep','tsserver','pwsh','chrome','chromium']:name='other'
   a=raw.rsplit(')',1)[1].split()
   result[f.parent.name]=(name,int(a[11])+int(a[12]),a[0],a[19])
  except (OSError,ValueError,IndexError):pass
 return result
a=scan();start=time.monotonic();time.sleep(3);b=scan();elapsed=time.monotonic()-start
cpu=collections.Counter();blocked=collections.Counter();allp=collections.Counter()
for pid,(name,t,state,ref) in b.items():
 allp[name]+=1
 if state=='D':blocked[name]+=1
 if pid in a and ref==a[pid][3]:cpu[name]+=round((t-a[pid][1])*100/os.sysconf('SC_CLK_TCK')/elapsed,2)
d['cpu']=cpu.most_common(8);d['wait']=blocked.most_common(6);d['tasks']=allp.most_common(8)
for k in ('cpu','io','memory'):
 f=P('/proc/pressure/'+k)
 if f.exists():d[k+'pressure']=f.read_text().splitlines()[0][:65]
fd=os.open('/tmp/xj-sh-capacity-hostload1-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY