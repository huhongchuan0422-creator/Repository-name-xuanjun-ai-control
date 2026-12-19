#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import json,os,re,hashlib
name='pr122-locale21-43a4d9ebbf28'
b=Path('/var/www/wenwenwenyiyiyi.work')
r=json.loads((b/'transactions'/(name+'.json')).read_bytes())
d=dict(current=(b/'current').resolve().name,state=r['state'],last_stage=r['last_stage'])
c=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
s=c.read_text();d['conf']=hashlib.sha256(c.read_bytes()).hexdigest()
d['public']=[x.strip()[:180] for x in s.splitlines() if re.match(r'^\s*(?:location\s|try_files\s|index\s)',x) and re.search(r'/assets|downloads|marketplace|orbit|geo-growth|projects/|^ *try_files +\$uri|^ *location +/ *\{|^ *index +index|zh-cn|sitemap',x) and not re.search(r'customer|api/|proxy_pass|private|internal|admin',x)][:24]
d['literalRelease']='pr122-orbit21-e0ea8925-r2' in s
d['status']={}
for f in [Path('/var/log/nginx/access.log')]+[Path(a) for a in re.findall(r'^\s*access_log\s+(/var/log/nginx/[\w.-]+)',s,re.M)]:
    if not f.is_file() or f.is_symlink():continue
    with f.open('rb') as fp:
        fp.seek(max(0,f.stat().st_size-2500000))
        for l in fp:
            if b'Xuanjun-Release-Check' not in l or b'19/Dec/2026:' not in l:continue
            m=re.search(rb'19/Dec/2026:(?:08|16):44:[0-9]{2} [^]]+\] "GET (/[-a-z0-9./]*) HTTP/[.0-9]+" ([0-9]{3})',l)
            if m and len(d['status'])<30:d['status'][m[1].decode()]=int(m[2])
d['stage']='checked'
p='/tmp/'+name+'-inspect.jsonl'
fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as out:out.write(json.dumps(d)+'\n')
PY
