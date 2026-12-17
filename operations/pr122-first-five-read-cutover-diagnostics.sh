#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import collections, datetime, hashlib, json, os, re, subprocess
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
old=base/'releases/pr122-website-domain-brand-20261212-01'
new=base/'releases/pr122-first-five-be9b5c17'
r=json.loads((base/'transactions/pr122-first-five-be9b5c17.json').read_bytes())
start=datetime.datetime(2026,12,17,5,1,40,tzinfo=datetime.timezone.utc).timestamp()
stop=datetime.datetime(2026,12,17,5,2,25,tzinfo=datetime.timezone.utc).timestamp()
paths={'/','/downloads/','/en/downloads/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/','/sitemap.xml'}
results={}
for f in Path('/var/log/nginx').glob('*access*'):
    if not f.is_file() or f.is_symlink() or f.suffix=='.gz': continue
    with f.open('rb') as h:
        h.seek(max(0,f.stat().st_size-4000000))
        for line in h:
            m=re.search(rb'\[([^\]]+)\] "GET ([^ ?"]+) HTTP/[^"]+" (\d{3}) ',line)
            if not m: continue
            route=m[2].decode('ascii','ignore')
            if route not in paths or b'Python-urllib' not in line: continue
            try: time=datetime.datetime.strptime(m[1].decode(),'%d/%b/%Y:%H:%M:%S %z').timestamp()
            except ValueError: continue
            if start<=time<=stop:
                item=results.setdefault(route,collections.Counter());item[m[3].decode()]+=1
nginx=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,timeout=10)
stats={'current_prior':(base/'current').resolve()==old,'state':r.get('state'),'last_stage':r.get('last_stage'),'csp_same':(old/'release-metadata/inline-csp.conf').read_bytes()==(new/'release-metadata/inline-csp.conf').read_bytes(),'http_probe_status_counts':results,'nginx_test':nginx.returncode,'configured_website_root':str(base/'current/public') in nginx.stdout,'has_index_try_files':'$uri/index.html' in nginx.stdout,'has_directory_index':'index index.html' in nginx.stdout}
f='/tmp/pr122-first-five-diagnostic-49980318747.json'
fd=os.open(f,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as out:
    os.fchmod(out.fileno(),0o644)
    json.dump(stats,out,sort_keys=True)
PY
