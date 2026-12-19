#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,os,re,json,subprocess,tempfile,socket,http.client,time
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=conf.read_bytes()
assert sha(before)=='8797083379a44dfa056ad64711d0452b12b9dc337224e139b42bd977be0c2fec'
root=b'    root $xj_locale21_root;'
api='/api/public/saas/catalog/v1'
source=Path('/var/lib/xuanjun-saas-catalog/public/catalog.json')
assert before.count(root)==1 and api.encode() not in before
rule='''    location = /api/public/saas/catalog/v1 {
        limit_except GET { deny all; }
        alias /var/lib/xuanjun-saas-catalog/public/catalog.json;
        default_type application/json;
        disable_symlinks on;
        open_file_cache off;
        etag off;
        if_modified_since off;
        include /etc/nginx/pr122-minimal-cutover/static-security.conf;
        add_header Cache-Control "no-store, max-age=0" always;
    }'''
after=before.replace(root,root+b'\n'+rule.encode(),1)
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
ng='/usr/sbin/nginx'
with tempfile.TemporaryDirectory(prefix='public-catalog-route-') as run:
 p=Path(run); (p/'site').write_bytes(after)
 includes='\n'.join('    include '+str(p/'site' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
 (p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
 subprocess.run([ng,'-t','-c',str(p/'full.conf')],capture_output=True,check=True,timeout=25)
 with socket.socket() as sock:
  sock.bind(('127.0.0.1',0));port=sock.getsockname()[1]
 os.chmod(p,0o711)
 tmp=p/'empty.json'
 isolated=rule.replace(str(source),str(tmp))
 cfg=p/'test.conf'
 cfg.write_text('error_log stderr;pid '+str(p/'ng.pid')+'; events {} http { access_log off; server { listen 127.0.0.1:'+str(port)+'; root '+str(p/'missing')+'; '+isolated+' } }')
 proc=subprocess.Popen([ng,'-c',str(cfg),'-g','daemon off;'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
 try:
  time.sleep(.6)
  def get(method='GET',u=api):
   c=http.client.HTTPConnection('127.0.0.1',port,timeout=3)
   try:
    c.request(method,u);r=c.getresponse();return r,r.read()
   finally:c.close()
  assert get()[0].status==404
  for rev in [1,2]:
   raw=json.dumps({'revision':rev,'items':[]}).encode()
   t=p/'staged';t.write_bytes(raw);os.chmod(t,0o644);os.replace(t,tmp)
   r,b=get()
   assert r.status==200 and b==raw and r.getheader('Content-Type').startswith('application/json')
   assert 'no-store' in r.getheader('Cache-Control','')
  assert get('POST')[0].status==403 and get('DELETE')[0].status==403 and get('GET',api+'/')[0].status==404
  tmp.unlink();assert get()[0].status==404
 finally:
  proc.terminate();proc.wait(timeout=8)
assert conf.read_bytes()==before
PY
