#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
from pathlib import Path
import json,os,re,hashlib,shutil
c=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert hashlib.sha256(c.read_bytes()).hexdigest()=='09cc99a7f814235b7f84915b45f1361216a8dd6999420f725e7321b9d2c8ee24'
b=Path('/var/www/wenwenwenyiyiyi.work')
s=c.read_text()
d={'stage':'checked','current':(b/'current').resolve().name,'state':'public-vhost','status':{k:shutil.disk_usage(k).free//1048576 for k in ['/var/www','/var/lib','/var/log']}}
d['public']=[x.strip()[:135] for x in s.splitlines() if re.match(r'^\s*(?:location\s|try_files\s|root\s|index\s)',x) and not re.search('proxy_pass|password|admin|private|internal|api/|customer|alias|token',x,re.I)][:60]
d['paths']=[x for x in re.findall(r'location\s*=\s*(/[\w./-]*)\s*{',s) if re.fullmatch(r'/(?:|index\.html|sitemap\.xml|(?:en/|zh-cn/)?(?:marketplace|solutions|guides|capabilities|projects/geo-growth)(?:/[\w-]*)*/?|[a-z-]{2,7}/)',x)]
p='/tmp/pr122-locale21-43a4d9ebbf28-inspect-r14.jsonl'
fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as out:out.write(json.dumps(d)+'\n')
PY
