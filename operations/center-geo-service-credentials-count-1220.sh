#!/bin/bash
set -euo pipefail
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path as P
import os,hashlib,json,subprocess,io,socket,zipfile,sys,time,fcntl,re
digest='cf6b215bbc78de4c991bc45feaa43cb9bca79af401b5aef2d35c60b6bc5131be'
def need(ok,why):
 if not ok:raise RuntimeError(why)
def system(*args):
 return subprocess.run(['systemctl',*args],check=True,timeout=15,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL).stdout.strip()
def put(p,raw):
 fd=os.open(p,os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o600)
 with os.fdopen(fd,'wb') as out:
  out.write(raw);out.flush();os.fchmod(fd,0o644)
details={}
def main():
 need(os.geteuid()==0,'ROOT')
 lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
 fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 src=P('/srv/xj-shanghai-publish/registered-incoming/ops-'+digest+'.zip')
 need(src.resolve()==src and src.is_file() and src.stat().st_size<1000000,'ZIP')
 raw=src.read_bytes()
 need(hashlib.sha256(raw).hexdigest()==digest,'DIGEST')
 name='xj-geo-t-'+str(os.getpid())
 sock='/run/'+name+'.sock'
 reader=P('/run/'+name+'.py')
 folder=P('/run/systemd/system')
 unit=folder/(name+'.service');listener=folder/(name+'.socket')
 need(not any(os.path.lexists(x) for x in (reader,unit,listener,sock)),'OCCUPIED')
 with zipfile.ZipFile(io.BytesIO(raw)) as z:
  app=z.read('xuanjun-geo-reader.py')
  def adapt(ext):
   return z.read('deploy/pr122-customer-center/xuanjun-customer-geo.'+ext).decode().replace('xuanjun-customer-geo',name).replace('/usr/local/libexec/xuanjun-geo-reader.py',str(reader))
  service=adapt('service');bind=adapt('socket')
  need('LoadCredential' not in service and 'DynamicUser=yes' in service and 'ExecStart=/usr/bin/python3 -I -B '+str(reader) in service,'ISOLATION')
  need('ListenStream='+sock in bind and 'SocketGroup=xuanjun-customer' in bind,'BIND')
 created=[]
 try:
  for p,b in ((reader,app),(unit,service.encode()),(listener,bind.encode())):
   put(p,b);created.append(p)
  system('daemon-reload')
  system('start',listener.name)
  need(system('show','-p','FragmentPath','--value',listener.name)==os.fsencode(listener),'UNIT')
  need(system('show','-p','DynamicUser','--value',unit.name)==b'yes','DYNAMIC')
  cred=system('show','-p','LoadCredential','--value',unit.name)
  details['presentation']=next((k for k in ['[not set]','[unprintable]','[unprintable value]','[unavailable]','(null)','[]','n/a','[not available]','-','{}',''] if k.encode()==cred),'OTHER')
  details['length']=len(cred)
  details['dropin']=bool(system('show','-p','DropInPaths','--value',unit.name))
  details['effective_directive']=any(re.match(rb'^(Load|Set|Import)Credential',x.strip()) for x in system('cat',unit.name).splitlines())
  path=system('show','-p','Id','--value',unit.name)
  ident=subprocess.check_output(['busctl','call','org.freedesktop.systemd1','/org/freedesktop/systemd1','org.freedesktop.systemd1.Manager','GetUnit','s',unit.name]).decode().strip().split('"')[1]
  info=subprocess.run(['busctl','get-property','org.freedesktop.systemd1',ident,'org.freedesktop.systemd1.Service','LoadCredential'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
  details['dbus_read']=info.returncode==0
  details['dbus_empty']=bool(re.fullmatch(rb'a\(ss\) 0',info.stdout.strip()))
  need(not details['effective_directive'] and not details['dropin'] and details['dbus_empty'],'CREDENTIALS')
  import pwd
  # Match the worker's UID with no supplemental groups. Read one fixed public URL.
  who=pwd.getpwnam('xuanjun-customer')
  client="""import socket,json,sys,re
with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as c:
 c.settimeout(7);c.connect(sys.argv[1]);c.sendall(b'CHECK1\\n')
 with c.makefile('rb') as f:data=json.loads(f.read(1025))
 if (data.get('http_status')!=200 or data.get('readable') is not True or
     data.get('noindex') is not False or data.get('canonical')!='SELF' or
     not re.fullmatch('[a-f0-9]{64}',data.get('html_sha256',''))):sys.exit(2)
"""
  r=subprocess.run(['/usr/bin/python3','-I','-B','-c',client,sock],user=who.pw_uid,group=who.pw_gid,extra_groups=[],env={'PATH':'/usr/bin:/bin'},cwd='/',stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=10)
  need(r.returncode==0,'PAGE' if r.returncode==2 else 'SOCKET')
 finally:
  if listener in created:subprocess.run(['systemctl','stop',listener.name,unit.name],timeout=20,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  for f in reversed(created):f.unlink(missing_ok=True)
  system('daemon-reload')
  need(not any(os.path.lexists(x) for x in (reader,unit,listener,sock)),'CLEANUP')
 print('GEO_SITE ISOLATED_SOCKET PASS')
def report(why,line=0):
 import pwd
 d={'why':why,'line':line,**details}
 fd=os.open('/tmp/xj-sh-capacity-geosockdb-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'w') as f:
  json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
try:main();report('OK')
except BaseException as e:
 reason=str(e) if type(e)==RuntimeError and re.fullmatch('[A-Z_]+',str(e)) else type(e).__name__
 import traceback
 report(reason,traceback.extract_tb(e.__traceback__)[-2].lineno if type(e)==RuntimeError else traceback.extract_tb(e.__traceback__)[-1].lineno)
 print('GEO_SITE ISOLATED_SOCKET STOP',reason)
 raise SystemExit(1)
PY
