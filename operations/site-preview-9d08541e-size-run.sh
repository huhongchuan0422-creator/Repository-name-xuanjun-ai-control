#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,os,stat,subprocess as sp,time,socket,http.client
from pathlib import Path
unit='xj-preview-9d08541e'
pin='75bb166b1a80a622739126a9193cd0b6ba50c24981ea4e5d1b6410514f8639a1'
base=Path('/srv/xj-shanghai-publish/registered-incoming')
src=base/('ops-'+pin+'.zip')
run=Path('/run')/unit
dest=Path('/run')/(unit+'-physical.pyz')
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
need(not run.exists(),33)
reuse=dest.exists()
if reuse:
 st=dest.lstat()
 need(stat.S_ISREG(st.st_mode) and st.st_uid==0 and st.st_nlink==1 and st.st_size==169394 and not st.st_mode&0o077,37)
 need(hashlib.sha256(dest.read_bytes()).hexdigest()==pin,38)
state=Path('/var/lib')/unit
if state.exists():
 need(state.resolve()==Path('/var/lib/private')/unit and state.stat().st_mode&0o077==0,35)
 need(set(p.name for p in state.iterdir())<={'db','db-key'},36)
need(sp.run(['systemctl','show',unit+'.service','-p','LoadState','--value'],stdout=sp.PIPE).stdout.strip()==b'not-found',22)
with os.fdopen(os.open(src,os.O_NOFOLLOW|os.O_RDONLY|os.O_NONBLOCK),'rb') as f:
 st=os.fstat(f.fileno())
 need(stat.S_ISREG(st.st_mode) and st.st_size==169394 and st.st_nlink==1,23)
 data=f.read(169395)
need(hashlib.sha256(data).hexdigest()==pin,24)
ok=started=False
if not reuse:
 with dest.open('xb') as f:f.write(data)
try:
 opts=['DynamicUser=yes','RuntimeDirectory='+unit,'RuntimeDirectoryMode=0700','StateDirectory='+unit,'StateDirectoryMode=0700','UMask=0077','PrivateTmp=yes','PrivateDevices=yes','PrivateNetwork=yes','RestrictAddressFamilies=AF_UNIX','ProtectSystem=strict','ProtectHome=yes','NoNewPrivileges=yes','CapabilityBoundingSet=','InaccessiblePaths=-/srv -/run/credentials -/etc/xuanjun -/var/lib/xuanjun-customer-center','MemoryMax=256M','TasksMax=16','StandardOutput=journal','StandardError=journal']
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
 if not (run/'admin.sock').is_socket():
  log=sp.run(['journalctl','-u',unit+'.service','--since','20 seconds ago','--no-pager','-o','cat'],capture_output=True).stdout
  for i,word in enumerate([b'CHECK failed database',b'CHECK failed web',b'CHECK failed isolated imports',b'CHECK failed input',b'CHECK failed app',b'CHECK failed listener',b'PermissionError',b'FileNotFoundError',b'ImportError',b'Failed at step',b'ModuleNotFound',b'No module named',b'Operation not permitted',b'CHECK failed management']):
   if word in log:raise SystemExit(160+i)
  raise SystemExit(26)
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
  if started and sp.run(['systemctl','is-active','--quiet',unit]).returncode==0:sp.run(['systemctl','stop',unit],check=True)
  if not reuse:dest.unlink()
PY
