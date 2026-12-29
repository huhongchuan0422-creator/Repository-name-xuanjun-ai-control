#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,stat,subprocess as sp,time,socket,http.client
from pathlib import Path
unit='xj-preview-9d08541e'
pin='8e142587fd14066d1fe475d8eb9902b06d3d37fd738d609be535ccd8c3142934'
base=Path('/srv/xj-shanghai-publish/registered-incoming')
src=base/('ops-'+pin+'.zip')
run=Path('/run')/unit
dest=Path('/run')/(unit+'.pyz')
exe='/usr/local/lib/xuanjun-customer-runtime/venv/bin/python'
def need(cond,n):
 if not cond:raise SystemExit(n)
import sys
def report(t,v,tb):
 import traceback
 line=traceback.extract_tb(tb)[-1].lineno
 os._exit(50+min(100,line))
sys.excepthook=report
need(os.getuid()==0 and src.resolve(strict=True)==src,20)
if sp.run(['systemctl','is-active','--quiet',unit]).returncode==0:raise SystemExit(32)
need(not run.exists() and not dest.exists() and not (Path('/var/lib')/unit).exists(),21)
need(sp.run(['systemctl','show',unit+'.service','-p','LoadState','--value'],stdout=sp.PIPE).stdout.strip()==b'not-found',22)
with os.fdopen(os.open(src,os.O_NOFOLLOW|os.O_RDONLY|os.O_NONBLOCK),'rb') as f:
 st=os.fstat(f.fileno())
 need(stat.S_ISREG(st.st_mode) and st.st_size==169199 and st.st_nlink==1,23)
 data=f.read(169200)
need(hashlib.sha256(data).hexdigest()==pin,24)
ok=started=False
with dest.open('xb') as f:f.write(data)
try:
 opts=['DynamicUser=yes','RuntimeDirectory='+unit,'RuntimeDirectoryMode=0700','StateDirectory='+unit,'StateDirectoryMode=0700','UMask=0077','PrivateTmp=yes','PrivateDevices=yes','PrivateNetwork=yes','RestrictAddressFamilies=AF_UNIX','ProtectSystem=strict','ProtectHome=yes','NoNewPrivileges=yes','CapabilityBoundingSet=','InaccessiblePaths=-/srv -/run/credentials -/etc/xuanjun -/var/lib/xuanjun-customer-center','MemoryMax=256M','TasksMax=16','StandardOutput=null','StandardError=null']
 cmd=['systemd-run','--collect','--unit='+unit,'--service-type=exec']+['--property='+v for v in opts]+[exe,'-IB',str(dest),'serve']
 # Permit only the transient unit to read the pinned file.
 dest.chmod(0o400)
 cmd.insert(4,'--property=LoadCredential=preview:'+str(dest))
 cmd[-2]='/run/credentials/'+unit+'.service/preview'
 cmd=[c.replace(' -/run/credentials ',' ') for c in cmd]
 need(sp.run(cmd).returncode==0,25)
 started=True
 for _ in range(60):
  if (run/'admin.sock').is_socket():break
  time.sleep(.2)
 need((run/'admin.sock').is_socket(),26)
 def check(path,status,n):
  with socket.socket(socket.AF_UNIX) as c:
   c.settimeout(4)
   c.connect(str(run/'admin.sock'))
   c.sendall(('GET /customer/center/'+path+' HTTP/1.1\r\nHost: xuanjunai.xin\r\nConnection: close\r\n\r\n').encode())
   r=http.client.HTTPResponse(c);r.begin()
   need(r.status==status and not r.getheader('Set-Cookie'),n)
   if status==303:need(r.getheader('Location')=='/customer/center/#xj-admin',n)
 check('',200,27)
 check('management/',303,28)
 time.sleep(3)
 need(sp.run(['systemctl','is-active','--quiet',unit]).returncode==0,29)
 check('app.js',200,30)
 ok=True
finally:
 if not ok:
  if started:sp.run(['systemctl','stop',unit],check=True)
  dest.unlink()
PY
