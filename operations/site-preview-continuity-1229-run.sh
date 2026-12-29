#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import ssl,socket,http.client,subprocess as sp,os,stat
from pathlib import Path
unit='xj-preview-9d08541e'
if sp.run(['systemctl','is-active','--quiet',unit]).returncode:raise SystemExit(31)
sock=Path('/run')/unit/'admin.sock'
if not sock.is_socket() or sock.parent.stat().st_mode&0o077:raise SystemExit(32)
def read(host):
 with socket.socket(socket.AF_UNIX) as c:
  c.settimeout(4)
  c.connect(str(sock))
  c.sendall(('GET /customer/center/management/ HTTP/1.1\r\nHost: '+host+'\r\nConnection: close\r\n\r\n').encode())
  r=http.client.HTTPResponse(c);r.begin()
  return r.status
if read('xuanjunai.xin')!=303 or read('wrong.invalid')!=403:raise SystemExit(33)
domain='xuanjunai.xin'
with socket.create_connection(('127.0.0.1',443),timeout=5) as conn:
 with ssl.create_default_context().wrap_socket(conn,server_hostname=domain) as tls:
  names={n for k,n in tls.getpeercert().get('subjectAltName',[]) if k=='DNS'}
choices=['admin-qa','center-qa','preview','staging','qa','test','sandbox']
if '*.'+domain in names:raise SystemExit(51)
for i,k in enumerate(choices):
 if k+'.'+domain in names:raise SystemExit(52+i)
raise SystemExit(50)
PY
