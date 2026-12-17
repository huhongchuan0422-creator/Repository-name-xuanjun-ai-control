#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,re,socket,subprocess,tempfile,time,urllib.error,urllib.request
from pathlib import Path
old=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
content=old.read_bytes()
root=b'    root /var/www/wenwenwenyiyiyi.work/current/public;'
assert content.count(root)==1 and b'location = /downloads/' not in content
route=b'\n    location = /downloads/ {\n        limit_except GET { deny all; }\n        try_files /downloads/index.html =404;\n    }'
candidate=content.replace(root,root+route,1)
p=Path(tempfile.mkdtemp(prefix='pr122-download-exact-',dir='/var/lib/xj-cloud-release-intake'))
(p/'vhost.before').write_bytes(content);(p/'vhost.after').write_bytes(candidate)
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
includes='\n'.join('    include '+str(p/'vhost.after' if f==old else f)+';' for f in sorted(old.parent.glob('*.conf')))
(p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
test=subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,text=True)
assert test.returncode==0,'FULL_NGINX_TEST'
rel=Path('/var/www/wenwenwenyiyiyi.work/releases/pr122-first-five-be9b5c17-r2/public')
sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close()
cfg=p/'isolated.conf'
cfg.write_text('error_log stderr; pid '+str(p/'test.pid')+'; events {} http { access_log off; server { listen 127.0.0.1:'+str(port)+'; root '+str(rel)+'; '+route.decode()+' location / { return 404; } } }')
proc=subprocess.Popen(['/usr/sbin/nginx','-p',str(p)+'/', '-c',str(cfg),'-g','daemon off;'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
out={}
try:
    time.sleep(.5)
    for method,path in [('GET','/downloads/'),('POST','/downloads/'),('GET','/downloads/unchecked.exe')]:
        try:
            with urllib.request.urlopen(urllib.request.Request('http://127.0.0.1:'+str(port)+path,method=method),timeout=3) as r:
                out[method+' '+path]=[r.status,r.read()==(rel/'downloads/index.html').read_bytes()]
        except urllib.error.HTTPError as e: out[method+' '+path]=[e.code,False]
finally:
    if proc.poll() is None: proc.terminate()
    proc.wait(timeout=5)
assert out=={'GET /downloads/':[200,True],'POST /downloads/':[403,False],'GET /downloads/unchecked.exe':[404,False]},'EXACT_ROUTE_TEST'
assert old.read_bytes()==content
result={'full_config_test':True,'http':out,'dir':str(p),'before_sha256':hashlib.sha256(content).hexdigest(),'after_sha256':hashlib.sha256(candidate).hexdigest()}
fd=os.open('/tmp/pr122-first-five-download-exact-plan.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as f:
    os.fchmod(f.fileno(),0o644);json.dump(result,f)
PY
