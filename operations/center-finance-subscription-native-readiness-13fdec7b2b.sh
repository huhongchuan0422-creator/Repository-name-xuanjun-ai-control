#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib, os, platform, ssl, stat, subprocess, sys, zipfile
from io import BytesIO
from pathlib import Path
from urllib.request import Request, HTTPRedirectHandler, ProxyHandler, build_opener
from urllib.parse import urlsplit

if platform.machine() != 'x86_64' or not Path('/run/systemd/system').is_dir():
    sys.exit(61)
if sys.version_info < (3, 10):
    sys.exit(62)
version = subprocess.check_output(['/usr/bin/systemd-run', '--version'], timeout=3)
if int(version.split()[1]) < 247:
    sys.exit(63)

pin='b171cb8a682884fa94d3afe3e831272cebd2433d6ad6d89dc3df8d7ac1cde2ce'
path=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
if path.resolve(strict=True)!=path:
    sys.exit(64)
with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as archive:
    info=os.fstat(archive.fileno())
    if not stat.S_ISREG(info.st_mode) or info.st_size>1024*1024:
        sys.exit(64)
    data=archive.read(1024*1024+1)
if hashlib.sha256(data).hexdigest()!=pin:
    sys.exit(64)
with zipfile.ZipFile(BytesIO(data)) as package:
    for name in ('shanghai_subscription_supervisor.py','vendor_enrollment.py','vendor_linux_native.py','codex_managed.py'):
        compile(package.read(name),name,'exec')

class ApprovedRelease(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, hdrs, newurl):
        url=urlsplit(newurl)
        if (url.scheme!='https' or url.hostname not in ('github.com','release-assets.githubusercontent.com','objects.githubusercontent.com')
                or url.port not in (443,None) or url.username or url.password):
            raise ValueError('Source changed')
        req=super().redirect_request(req,fp,code,msg,hdrs,newurl)
        req.method='HEAD'
        return req

source='https://github.com/openai/codex/releases/download/rust-v0.180.0/codex-x86_64-unknown-linux-musl.tar.gz'
try:
    with build_opener(ProxyHandler({}),ApprovedRelease()).open(Request(source,method='HEAD'),timeout=7) as response:
        if response.status!=200 or int(response.headers.get('Content-Length','0'))!=127284127:
            sys.exit(66)
except Exception:
    sys.exit(65)
PY
