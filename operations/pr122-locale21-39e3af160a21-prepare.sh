#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import os,re,hashlib,subprocess,json,socket,http.client,time
from pathlib import Path
job='pr122-locale21-39e3af160a21'
p=Path('/var/lib/xj-cloud-release-intake')/job
p.mkdir(mode=0o700,exist_ok=True)
assert p.resolve()==p and p.stat().st_uid==0
sha=lambda b:hashlib.sha256(b).hexdigest()
conf=Path('/etc/nginx/conf.d/pr122-apex-https.conf')
before=conf.read_bytes()
old='wenwenwenyiyiyi.work'
new='xuanjunai.xin'
assert conf.resolve()==conf and sha(before)=='ad60a56bd0f2216f7c140d9496a4873b802d7fb1dbfb4558c239234579d0a988'
insert=b'''
    set $xj_exact_public "$host:$request_method:$request_uri";
    if ($xj_exact_public ~ "^wenwenwenyiyiyi[.]work:(GET|HEAD):/(about(/brand-platform)?)?([?].*)?$") {
        return 301 https://xuanjunai.xin$request_uri;
    }
'''
hits=list(re.finditer(rb'(?m)^[ \t]*server_name\s+wenwenwenyiyiyi[.]work\s*;',before))
assert len(hits)==1
i=hits[0].end()
after=before[:i]+insert+before[i:]
assert after.replace(insert,b'',1)==before
(p/'before').write_bytes(before);(p/'after').write_bytes(after)
ng='/usr/sbin/nginx'
main=Path('/etc/nginx/nginx.conf').read_text()
regex=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(regex,main))==1
inc='\n'.join('    include '+str(p/'after' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
(p/'check').write_text(re.sub(regex,lambda m:inc,main))
subprocess.run([ng,'-t','-c',str(p/'check')],capture_output=True,check=True,timeout=15)
def verify(rule):
 with socket.socket() as s:
  s.bind(('127.0.0.1',0));port=s.getsockname()[1]
 cfg=p/'isolated'
 cfg.write_text('daemon off; master_process off; pid '+str(p/'probe.pid')+'; error_log stderr; events {} http { access_log off; server {listen 127.0.0.1:'+str(port)+'; server_name '+old+'; '+rule+' location / { return 204; } } }')
 proc=subprocess.Popen([ng,'-c',str(cfg)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  time.sleep(.4);assert proc.poll() is None
  def get(u,m='GET',h=old):
   c=http.client.HTTPConnection('127.0.0.1',port,timeout=4)
   c.request(m,u,headers={'Host':h})
   r=c.getresponse();r.read();c.close()
   return r.status,r.getheader('Location')
  for u in ['/','/about','/about/brand-platform']:
   for q in ['','?ref=a%2Fb&x=1']:
    for m in ['GET','HEAD']:
     assert get(u+q,m)==((301,'https://'+new+u+q) if rule else (204,None))
   for h in ['www.'+old,new,'service.'+old]:assert get(u,h=h)==(204,None)
   for m in ['PUT','POST','OPTIONS']:assert get(u,m)==(204,None)
  for u in ['/about/','/about/brand-platform/','/customer/center/','/api/','/payment','/billing/','/.well-known/acme-challenge/check','/login','/admin','/customer/center/api/me','/robots.txt','/zh-cn/']:
   assert get(u)==(204,None)
 finally:
  proc.terminate();proc.wait(timeout=8)
verify(insert.decode());verify('')
assert conf.read_bytes()==before
(p/'ok').write_text(sha(after))
PY
