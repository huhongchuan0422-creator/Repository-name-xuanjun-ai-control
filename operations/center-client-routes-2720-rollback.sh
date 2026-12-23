#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,os,hashlib,zipfile,io,subprocess,json,re,tempfile,fcntl,time
action='rollback'
digest='2720e9e7284857a97215643f9f37282f15c10165d43358c95cb6b1b94f75fb1e'
def check(v,n):
 if not v:sys.exit(n)
d=Path('/var/lib/xj-cloud-release-intake/enterprise-routes-'+digest[:16])
check(d.resolve()==d,34)
d.mkdir(exist_ok=True,mode=0o700)
lock=open(d/'lock','a')
fcntl.flock(lock,fcntl.LOCK_EX)
target=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
check(target.resolve()==target and target.is_file(),35)
before=d/'vhost.before'
after=d/'vhost.after'
sock='/run/xuanjun-customer-api/enterprise.sock'
prefix='/customer/center/api/'
routes="""\nlocation = /customer/center/api/enterprise {
    client_max_body_size 1048576;
    client_body_buffer_size 1048576;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Xuanjun-Client-IP $remote_addr;
    proxy_set_header Connection close;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_cache off;
    proxy_next_upstream off;
    proxy_read_timeout 300s;
    proxy_pass http://unix:/run/xuanjun-customer-api/enterprise.sock;
}
location = /customer/center/api/chat-files {
    client_max_body_size 190000;
    client_body_buffer_size 190000;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Xuanjun-Client-IP $remote_addr;
    proxy_set_header Connection close;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_cache off;
    proxy_next_upstream off;
    proxy_read_timeout 300s;
    proxy_pass http://unix:/run/xuanjun-customer-api/enterprise.sock;
}
location = /customer/center/api/acp {
    client_max_body_size 8192;
    client_body_buffer_size 8192;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Xuanjun-Client-IP $remote_addr;
    proxy_set_header Connection close;
    proxy_request_buffering off;
    proxy_buffering off;
    proxy_cache off;
    proxy_next_upstream off;
    proxy_read_timeout 300s;
    proxy_pass http://unix:/run/xuanjun-customer-api/enterprise.sock;
}"""
def validate(active):
 global fail
 for idx,(suffix,body,expected) in enumerate([
  ('enterprise',{'action':'login','login':'','password':''},400 if active else 403),
  ('enterprise',{'action':'me'},403),('partner',{},403),('chat-files',{},403),('acp',{},403)]):
  res=subprocess.run(['curl','--noproxy','*','--max-time','6','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-o','/dev/null','-w','%{http_code}','-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','--data-binary',json.dumps(body),'https://xuanjunai.xin'+prefix+suffix],capture_output=True)
  if res.returncode or res.stdout!=str(expected).encode():
   fail=60+idx*10+{b'403':1,b'404':2,b'200':3,b'400':4,b'502':5,b'503':6}.get(res.stdout,8)
   return False
 return True
def swap(a,b):
 check(target.read_bytes()==a.read_bytes(),48)
 old=target.stat()
 fd,tmp=tempfile.mkstemp(dir=target.parent)
 with os.fdopen(fd,'wb') as f:
  f.write(b.read_bytes());f.flush();os.fchown(fd,old.st_uid,old.st_gid);os.fchmod(fd,old.st_mode&0o777);os.fsync(fd)
 os.replace(tmp,target)
def reload():
 subprocess.run(['/usr/sbin/nginx','-t'],check=True)
 subprocess.run(['systemctl','reload','nginx'],check=True)
 time.sleep(2)
if action=='prepare':
 check(validate(False),37)
 text=target.read_text()
 names=list(re.finditer(r'(?m)^[ \t]*server_name\s+xuanjunai\.xin(?:\s+[^;\n]+)?;',text))
 check(Path(sock).is_socket() and sock not in text and not any('location = '+prefix+n in text for n in ('enterprise','chat-files','acp')),51)
 check(len(names)>0,52)
 anchors=[]
 for m in names:
  head=text[:m.start()]
  servers=list(re.finditer(r'(?m)^\s*server\s*\{',head))
  if servers and re.search(r'\blisten\s+[^;]*\b443\b',head[servers[-1].end():]):anchors.append(m.end())
 check(len(anchors)==1,53)
 anchor=anchors[0]
 main=Path('/etc/nginx/nginx.conf').read_text()
 pat=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
 check(len(re.findall(pat,main))==1,39)
 check(not before.exists() and not after.exists(),40)
 before.write_bytes(target.read_bytes())
 after.write_text(text[:anchor]+routes+text[anchor:])
 inc='\n'.join('    include '+str(after if f==target else f)+';' for f in sorted(target.parent.glob('*.conf')))
 (d/'test.conf').write_text(re.sub(pat,lambda _:inc,main))
 check(subprocess.run(['/usr/sbin/nginx','-t','-c',str(d/'test.conf')]).returncode==0,41)
 (d/'ready').write_text(hashlib.sha256(before.read_bytes()+after.read_bytes()).hexdigest())
else:
 check((d/'ready').read_text()==hashlib.sha256(before.read_bytes()+after.read_bytes()).hexdigest(),44)
 if action=='rollback':
  swap(after,before);reload();check(validate(False),45)
 else:
  check(Path(sock).is_socket(),46)
  if action=='activate':
   check(validate(False),47)
   swap(before,after)
   try:
    reload()
    for retry in range(5):
     if validate(True):break
     time.sleep(2)
    else:sys.exit(fail)
   except BaseException:
    swap(after,before);reload();raise
  else:check(target.read_bytes()==after.read_bytes() and validate(True),50)
PY