#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,ssl,http.client,socket
host='xuanjunai.xin'
class Local(http.client.HTTPSConnection):
 def connect(self):
    self.sock=ssl.create_default_context().wrap_socket(socket.create_connection(('127.0.0.1',443),8),server_hostname=host)
def get(url,max_bytes):
    c=Local(host,timeout=12)
    try:
        c.request('GET',url,headers={'User-Agent':'Xuanjun-Website-Check','Accept-Encoding':'identity'})
        r=c.getresponse()
        assert r.status==200 and int(r.getheader('Content-Length'))<=max_bytes
        h=hashlib.sha256()
        data=b''
        used=0
        while True:
            chunk=r.read(262144)
            if not chunk:break
            used+=len(chunk)
            assert used<=max_bytes
            h.update(chunk)
            if url.endswith('.json'):data+=chunk
        assert used==int(r.getheader('Content-Length'))
        return used,h.hexdigest(),data
    finally:c.close()
for package,build,size,expected in [
 ('com.xuanjun.customer.review',13,1458827,'2b36937f93243df83df763fc6dc27991a7ca13e7b3b3cf5e2aa8c3d7c1796c27'),
 ('com.xuanjun.enterprise',58,87254711,'7d320344b98a69cc435919f1101921e4ea21e05a97d565d4fa16c73124df9ffb')]:
    path='/downloads/updates/android/'+package+'/'
    _,before,raw=get(path+'latest.json',2048)
    assert json.loads(raw)==dict(package=package,versionCode=build,bytes=size,sha256=expected)
    n,actual,_=get(path+str(build)+'.apk',size)
    assert n==size and actual==expected
    assert get(path+'latest.json',2048)[1]==before
PY
