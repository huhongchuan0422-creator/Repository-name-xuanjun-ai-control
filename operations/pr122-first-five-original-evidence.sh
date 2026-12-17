#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import collections,datetime,json,os,re,subprocess
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
r=json.loads((base/'transactions/pr122-first-five-be9b5c17.json').read_bytes())
names={'/','/downloads/','/en/downloads/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/','/sitemap.xml'}
cfg=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,timeout=10).stdout
logs=set(re.findall(r'(?m)^\s*access_log\s+(/[^\s;]+)',cfg))
logs.update(str(p) for p in Path('/var/log/nginx').glob('*access*') if p.suffix!='.gz')
rows={}
for name in logs:
    f=Path(name)
    if not f.is_file(): continue
    with f.open('rb') as h:
        h.seek(max(0,f.stat().st_size-10000000))
        for line in h:
            m=re.search(rb'\[(17/Dec/2026:[^\]]+)\] "GET ([^ ?"]+) HTTP/[^"]+" (\d{3}) ',line)
            if not m: continue
            route=m[2].decode('ascii','ignore')
            if route not in names: continue
            try: d=datetime.datetime.strptime(m[1].decode(),'%d/%b/%Y:%H:%M:%S %z').astimezone(datetime.timezone.utc)
            except ValueError: continue
            if (d.hour,d.minute,d.second)<(5,1,45) or (d.hour,d.minute,d.second)>(5,2,26): continue
            key=route+' '+m[3].decode()+' '+('python' if b'Python-urllib' in line else 'other')
            rows[key]=rows.get(key,0)+1
j=subprocess.run(['/usr/bin/journalctl','--utc','-u','nginx','--since','2026-12-17 05:01:45 UTC','--until','2026-12-17 05:02:26 UTC','--no-pager','-o','cat'],capture_output=True,text=True,timeout=10)
stderr=j.stdout.lower()
out={'publisher_failure_recorded':'failure' in r,'rollback_envelope_failure_recorded':'target_envelope_failure' in r,'nginx_reload_start':stderr.count('reloading'),'nginx_reload_done':stderr.count('reloaded'),'nginx_emerg':stderr.count('[emerg]'),'nginx_failed':stderr.count('failed'),'public_routes':rows,'readable_configured_logs':sum(Path(x).is_file() for x in logs)}
fd=os.open('/tmp/pr122-first-five-original-evidence.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as f:
    os.fchmod(f.fileno(),0o644);json.dump(out,f,sort_keys=True)
PY
