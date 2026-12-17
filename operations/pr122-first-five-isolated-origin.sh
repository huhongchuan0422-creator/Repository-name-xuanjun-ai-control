#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,re,socket,subprocess,tempfile,time,urllib.error,urllib.request
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
rel=base/'releases/pr122-first-five-be9b5c17'
p=Path(tempfile.mkdtemp(prefix='pr122-isolated-http-',dir='/var/lib/xj-cloud-release-intake'))
p.chmod(0o755)
port_socket=socket.socket();port_socket.bind(('127.0.0.1',0));port=port_socket.getsockname()[1];port_socket.close()
cfg=p/'nginx.conf'
cfg.write_text('error_log stderr; pid '+str(p/'nginx.pid')+'; events {} http { access_log off; server { listen 127.0.0.1:'+str(port)+'; root '+str(rel/'public')+'; index index.html; include '+str(rel/'release-metadata/inline-csp.conf')+'; location / { try_files $uri $uri.html $uri/index.html =404; } } }')
exe='/usr/sbin/nginx'
test=subprocess.run([exe,'-t','-p',str(p)+'/', '-c',str(cfg)],capture_output=True,text=True)
out={'candidate_nginx_test':test.returncode,'http':{}}
routes={'/':'index.html','/downloads/':'downloads/index.html','/en/downloads/':'en/downloads/index.html','/zh-cn/projects/geo-growth/':'zh-cn/projects/geo-growth/index.html','/en/projects/geo-growth/':'en/projects/geo-growth/index.html','/sitemap.xml':'sitemap.xml'}
if test.returncode==0:
    proc=subprocess.Popen([exe,'-p',str(p)+'/', '-c',str(cfg),'-g','daemon off;'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
        time.sleep(.5)
        for route,leaf in routes.items():
            try:
                with urllib.request.urlopen('http://127.0.0.1:'+str(port)+route,timeout=2) as r:
                    out['http'][route]=[r.status,r.read(2_000_001)==(rel/'public'/leaf).read_bytes()]
            except urllib.error.HTTPError as e: out['http'][route]=[e.code,False]
    finally:
        if proc.poll() is None: proc.terminate()
        proc.wait(timeout=5)
fd=os.open('/tmp/pr122-first-five-isolated-http.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as o:
    os.fchmod(o.fileno(),0o644);json.dump(out,o,sort_keys=True)
PY
