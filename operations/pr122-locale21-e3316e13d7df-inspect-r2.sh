#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import re,json,os,shutil,hashlib
from pathlib import Path
name='pr122-locale21-e3316e13d7df'
web=Path('/var/www/wenwenwenyiyiyi.work')
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_bytes()
roots=[(web/'current').resolve()/'public']+[web/'public-deltas'/i.decode() for i in set(re.findall(rb'public-deltas/(pr122-locale21-[a-f0-9]{12})',conf))]
matches=0
for root in roots:
    if root.resolve()!=root or not root.is_dir():continue
    for f in root.glob('*.txt'):
        if not re.fullmatch('[0-9A-Za-z-]{8,128}',f.stem) or f.is_symlink() or not f.is_file() or f.stat().st_size>512:continue
        if f.read_bytes().strip()==f.stem.encode():matches+=1
res=dict(verifiedRootFiles=matches,configuredRoutes=bool(re.search(rb'indexnow|location\s*=\s*/[a-zA-Z0-9-]{8,128}\.txt',conf,re.I)),timer=bool(list(Path('/etc/systemd/system').glob('*indexnow*'))),roots=len(roots),freeMiB=shutil.disk_usage(web).free//1048576)
fd=os.open('/tmp/'+name+'-indexprobe.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as f:f.write(json.dumps(dict(stage='checked',state='read_only',current=hashlib.sha256(conf).hexdigest(),status=res))+'\n')
PY
