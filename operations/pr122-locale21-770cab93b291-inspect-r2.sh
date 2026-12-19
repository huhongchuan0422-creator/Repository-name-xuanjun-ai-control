#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import subprocess,json,shutil,os,hashlib,ssl,socket,http.client,ipaddress
data={}
def check():
 c=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,timeout=15,check=True).stdout.decode()
 data['routes']=[any('location' in l and k in l and not l.strip().startswith('#') for l in c.splitlines()) for k in ['/novel/','/zh-cn/novel/','/en/novel/','/novel/api','/shared-modules/brand/xuanjun-ai-xin.png']]
 data['tls_proxy']=('proxy_ssl_verify on;' in c)
 data['tun']=Path('/sys/class/net/tailscale0').is_dir()
 data['socket']=Path('/run/tailscale/tailscaled.sock').is_socket()
 data['unit']=subprocess.run(['systemctl','is-active','--quiet','tailscaled.service'],capture_output=True).returncode==0
 data['binary']=any(Path(k).is_file() for k in ['/usr/local/bin/tailscale','/usr/bin/tailscale','/opt/tailscale/tailscale'])
 def match(n):return hashlib.sha256(n.lower().rstrip('.').encode()).hexdigest()=='3d4975d00c9db056ddd2919622b36f4ec7dd5d725894d77dee69bbf1c7767073'
 import re
 data['nginx_target']=any(match(n) for n in re.findall(r'[\w.-]+\.ts\.net',c))
 rows=[l.split('#')[0].split() for l in Path('/etc/hosts').read_text().splitlines()]
 pairs=[(l[0],n) for l in rows for n in l[1:] if match(n)]
 if len(pairs)!=1:return 'no_host_mapping'
 ip,host=pairs[0]
 if ipaddress.ip_address(ip) not in ipaddress.ip_network('100.64.0.0/10') or not data['tun']:return 'no_private_route'
 h=http.client.HTTPSConnection(host,timeout=7,context=ssl.create_default_context())
 h._create_connection=lambda *a,**kw:socket.create_connection((ip,443),timeout=7)
 try:
  h.request('GET','/novel/login.js')
  r=h.getresponse()
  data['login_js']=r.status
  data['js']='javascript' in r.getheader('Content-Type','').lower()
  return 'verified' if r.status==200 and data['js'] else 'wrong_response'
 finally:h.close()
from pathlib import Path
try:state=check()
except Exception as e:state=type(e).__name__
fd=os.open('/tmp/pr122-locale21-770cab93b291-inspect2.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o600)
with os.fdopen(fd,'w') as o:
 os.fchmod(fd,0o644)
 o.write(json.dumps(dict(stage='checked',state=state,status=data))+'\n')
PY
