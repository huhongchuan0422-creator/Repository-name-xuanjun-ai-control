#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import http.client,socket,pathlib,subprocess
service='xuanjun-customer-center.service'
def pid():
 return int(subprocess.check_output(['/usr/bin/systemctl','show',service,'-p','MainPID','--value']))
p=pid()
assert p>1
path=pathlib.Path('/run/xuanjun-customer-api/http.sock')
assert path.is_socket() and path.resolve()==path
class Local(http.client.HTTPConnection):
 def connect(self):
  self.sock=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM)
  self.sock.settimeout(5)
  self.sock.connect(str(path))
c=Local('xuanjunai.xin')
c.request('GET','/customer/center/api/authorization/consume')
r=c.getresponse()
assert r.status==403 and r.headers.get_content_type()=='application/json'
c.close()
assert p==pid()
PY
