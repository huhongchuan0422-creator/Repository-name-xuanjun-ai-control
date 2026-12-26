#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import grp, hashlib, http.client, http.server, json, os, socket, socketserver, subprocess, sys, tempfile, threading, time, types, zipfile
from pathlib import Path
archive=Path('/srv/xj-shanghai-publish/registered-incoming/ops-ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d.zip')
assert hashlib.sha256(archive.read_bytes()).hexdigest()=='ab7aea5aee440989a2a586a8a5927fa99950343fbc1171e705a6e8409683555d'
with tempfile.TemporaryDirectory(prefix='office-proxy-',dir='/var/tmp') as tmp, zipfile.ZipFile(archive) as z:
    root=Path(tmp)
    group=grp.getgrnam('nginx')
    os.chown(tmp,-1,group.gr_gid)
    os.chmod(tmp,0o750)
    manifest=json.loads(z.read('manifest.json'))
    d='saas-1226/speech-integration/host/'
    def asset(name):
        data=z.read(d+name)
        assert hashlib.sha256(data).hexdigest()==manifest[d+name]
        return data
    scripts=types.ModuleType('scripts')
    center=types.ModuleType('scripts.office_center')
    center.PREFIX='/customer/center/api/office-speech/'
    center.ROUTES={'import','latest','minutes','text','transcript'}
    sys.modules['scripts']=scripts
    sys.modules['scripts.office_center']=center
    lane={}
    exec(compile(asset('office_listener.py'),'office_listener.py','exec'),lane)
    calls=[]
    class Endpoint(http.server.BaseHTTPRequestHandler):
        def log_message(self,*args):pass
        def do_GET(self):self.execute()
        def do_POST(self):self.execute()
        def execute(self):
            calls.append(self.path)
            self.reply(403,{})
        def reply(self,status,body):
            self.send_response(status)
            self.send_header('Content-Length','0')
            self.end_headers()
    upstream=str(root/'office.sock')
    front=str(root/'proxy.sock')
    routes=asset('office-routes.conf').decode().replace('/run/xuanjun-customer-api/office.sock',upstream)
    conf=root/'nginx.conf'
    conf.write_text('user nginx; daemon off; error_log stderr; pid '+str(root/'nginx.pid')+'; events {} http { access_log off; client_body_temp_path '+str(root/'body')+'; proxy_temp_path '+str(root/'upstream')+'; fastcgi_temp_path '+str(root/'fast')+'; uwsgi_temp_path '+str(root/'uwsgi')+'; scgi_temp_path '+str(root/'scgi')+'; server { listen unix:'+front+'; '+routes+' } }',encoding='utf8')
    command=['/usr/sbin/nginx','-p',tmp,'-c',str(conf)]
    if subprocess.run(command+['-t'],capture_output=True).returncode:raise SystemExit(131)
    def request(method,path):
        with socket.socket(socket.AF_UNIX) as sock:
            sock.settimeout(5)
            sock.connect(front)
            sock.sendall(f'{method} {path} HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Length: 0\r\n\r\n'.encode())
            response=http.client.HTTPResponse(sock)
            response.begin()
            return response.status
    with socketserver.UnixStreamServer(upstream,lane['handler'](Endpoint)) as service:
        os.chown(upstream,-1,group.gr_gid)
        os.chmod(upstream,0o660)
        thread=threading.Thread(target=service.serve_forever,daemon=True)
        thread.start()
        with subprocess.Popen(command,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL) as proxy:
            try:
                for _ in range(30):
                    if Path(front).is_socket():break
                    if proxy.poll() is not None:raise SystemExit(132)
                    time.sleep(.1)
                if request('POST',center.PREFIX+'import')!=403:raise SystemExit(133)
                if request('GET',center.PREFIX+'import')!=404:raise SystemExit(134)
                if request('POST',center.PREFIX+'unknown')!=404:raise SystemExit(135)
                if calls!=[center.PREFIX+'import']:raise SystemExit(136)
            finally:
                proxy.terminate()
                proxy.wait(timeout=10)
                service.shutdown()
                thread.join(timeout=5)
PY
