#!/bin/bash
set -eu
/usr/bin/python3.11 -IB - <<'PY'
from pathlib import Path
import hashlib,ipaddress,subprocess
root=Path('/var/lib/xj-model-intake-pki')
peer=root/'peer-uk-cb269bb91bcbb2f3c6203322d076450336f000279d96600ddc29809749a8a42d'/'server.crt'
def address(path,pin,content):
    assert path.resolve(strict=True)==path and path.stat().st_uid==0
    data=path.read_bytes()
    assert hashlib.sha256(data).hexdigest()==content
    info=subprocess.check_output(['/usr/bin/openssl','x509','-noout','-ext','subjectAltName'],input=data,timeout=5).decode().splitlines()
    assert len(info)==2 and info[1].strip().startswith('IP Address:')
    ip=ipaddress.IPv4Address(info[1].strip()[len('IP Address:'):])
    assert ip.is_global and hashlib.sha256(str(ip).encode()).hexdigest()==pin
    return str(ip)
address(root/'sh-scope-server-v1'/'server.crt','025e2cf7ff830562fbd969ec17f794919d6e0a2c5c00115472d433a86e1d2f1c','dbd86955e7ba560334196994b59dd549f24e0822c1ce95591ad538259da09389')
print(address(peer,'3446dc5bd7bca7cc1a3a8ebed78561c4b491513d74189a7e8c4ad95f74f2beb1','911b6007659a6fb3f90fc4825a49292089a2e125edf4dd3986cd444f60732d3a'))
PY
