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
 bin=shutil.which('tailscale')
 if not bin:return 'no_client'
 v=subprocess.run([bin,'status','--json'],capture_output=True,timeout=10)
 if v.returncode:return 'no_status'
 s=json.loads(v.stdout)
 if s.get('BackendState')!='Running':return 'inactive'
 peers=[p for p in (s.get('Peer') or {}).values() if hashlib.sha256(p.get('DNSName','').rstrip('.').lower().encode()).hexdigest()=='3d4975d00c9db056ddd2919622b36f4ec7dd5d725894d77dee69bbf1c7767073']
 if len(peers)!=1:return 'peer_not_visible'
 p=peers[0]
 if not p.get('Online'):return 'peer_offline'
 host=p['DNSName'].rstrip('.')
 ip=next((i for i in p['TailscaleIPs'] if ipaddress.ip_address(i) in ipaddress.ip_network('100.64.0.0/10')),None)
 if not ip:return 'no_private_target'
 h=http.client.HTTPSConnection(host,timeout=7,context=ssl.create_default_context())
 h._create_connection=lambda *a,**kw:socket.create_connection((ip,443),timeout=7)
 try:
  h.request('GET','/novel/login.js')
  r=h.getresponse()
  data['login_js']=r.status
  data['js']='javascript' in r.getheader('Content-Type','').lower()
  return 'verified' if r.status==200 and data['js'] else 'wrong_response'
 finally:h.close()
try:state=check()
except Exception as e:state=type(e).__name__
fd=os.open('/tmp/pr122-locale21-770cab93b291-inspect.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o600)
with os.fdopen(fd,'w') as o:
 os.fchmod(fd,0o644)
 o.write(json.dumps(dict(stage='checked',state=state,status=data))+'\n')
PY
