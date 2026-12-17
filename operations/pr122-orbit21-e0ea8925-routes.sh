#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,re,socket,subprocess,tempfile,time,urllib.error,urllib.request
from pathlib import Path
old=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
content=old.read_bytes()
root=b'    root /var/www/wenwenwenyiyiyi.work/current/public;'

b=Path('/var/www/wenwenwenyiyiyi.work')
assert (b/'current').resolve()==b/'releases/pr122-geo-robots-d8a28b1a', 'DRIFT'
r=json.loads((b/'transactions/pr122-orbit21-e0ea8925.json').read_text())
if r['state']!='ROLLED_BACK':raise SystemExit(52)
if hashlib.sha256(content).hexdigest()!='68cebf4b4462bfe70cdd1b277afa44887ab1b904edea3d21519c8ad36d356ed5':raise SystemExit(53)
assert content.count(root)==1 and b'global-orbit' not in content
routes={'/global-orbit/'+f:'/global-orbit/'+(f or 'index.html') for f in ['','orbit-e799.js','orbit-e799.css']}
route=''.join('\n    location = '+k+' { limit_except GET { deny all; } try_files '+v+' =404; }' for k,v in routes.items()).encode()
candidate=content.replace(root,root+route,1)
p=Path('/var/lib/xj-cloud-release-intake/orbit21-e0ea8925-routes');p.mkdir(mode=0o700)
(p/'vhost.before').write_bytes(content);(p/'vhost.after').write_bytes(candidate)
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
includes='\n'.join('    include '+str(p/'vhost.after' if f==old else f)+';' for f in sorted(old.parent.glob('*.conf')))
(p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
test=subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,text=True)
assert test.returncode==0,'FULL_NGINX_TEST'
rel=Path('/var/www/wenwenwenyiyiyi.work/releases/pr122-orbit21-e0ea8925/public')
sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close()
cfg=p/'isolated.conf'
cfg.write_text('error_log stderr; pid '+str(p/'test.pid')+'; events {} http { access_log off; server { listen 127.0.0.1:'+str(port)+'; root '+str(rel)+'; '+route.decode()+' location / { return 404; } } }')
proc=subprocess.Popen(['/usr/sbin/nginx','-p',str(p)+'/', '-c',str(cfg),'-g','daemon off;'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
out={}
try:
    time.sleep(.5)

    for path,fn in routes.items():
        with urllib.request.urlopen('http://127.0.0.1:'+str(port)+path,timeout=3) as r:
            assert r.status==200 and r.read()==(rel/fn[1:]).read_bytes()
    for method,path,code in [('POST','/global-orbit/',403),('GET','/global-orbit/other',404)]:
        try: urllib.request.urlopen(urllib.request.Request('http://127.0.0.1:'+str(port)+path,method=method),timeout=3)
        except urllib.error.HTTPError as e:assert e.code==code
        else:raise SystemExit(57)
finally:
    if proc.poll() is None:proc.terminate()
    proc.wait(timeout=5)
assert old.read_bytes()==content
(p/'ok').write_text(hashlib.sha256(candidate).hexdigest())
PY
