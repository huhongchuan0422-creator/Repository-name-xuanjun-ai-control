#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
from datetime import datetime,timezone
import subprocess,re,json,os
from collections import Counter
config=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert config.resolve()==config
s=config.read_text()
paths=['/','/zh-cn/about/brand-platform']
known=['OAI-SearchBot','Googlebot','bingbot','ChatGPT-User']
files={}
for file,fmt in re.findall(r'(?m)^\s*access_log\s+(/var/log/nginx/[\w.-]+)\s*([^;\s]*)',s):
    if '$' not in file:files[file]=fmt
files.setdefault('/var/log/nginx/access.log','default')
target=datetime(2026,12,26,21,17,51,tzinfo=timezone.utc).timestamp()
result=[]
for name,fmt in files.items():
    p=P(name)
    if p.resolve()!=p or not p.is_file():continue
    with p.open('rb') as f:
        f.seek(max(0,p.stat().st_size-16000000))
        if f.tell():f.readline()
        n=t=matches=ua=0
        counts=Counter()
        for line in f:
            n+=1
            row=line.decode('utf8','ignore')
            x=re.search(r'\d{2}/[A-Za-z]{3}/\d{4}:\d\d:\d\d:\d\d [+-]\d{4}|\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:\d\d)',row)
            if not x:continue
            t+=1
            try:stamp=datetime.strptime(x[0],'%d/%b/%Y:%H:%M:%S %z').timestamp() if '/' in x[0] else datetime.fromisoformat(x[0].replace('Z','+00:00')).timestamp()
            except ValueError:continue
            if abs(stamp-target)>120:continue
            matches+=1
            bot=next((u for u in known if u.lower() in row.lower()),None)
            if not bot:continue
            ua+=1
            hit=re.search(r'"(?:GET|HEAD) (/\S*) HTTP/[\d.]+" (\d{3})',row)
            if hit and hit[1].split('?',1)[0] in paths:
                counts[(paths.index(hit[1].split('?',1)[0]),bot,hit[2])]+=1
    result.append(dict(site=fmt!='default',minimal=fmt=='pr122_minimal_status',read=n,parsed=t,window=matches,uaMatches=ua,unverified=[[i,u,code,c] for (i,u,code),c in counts.items()]))
out=P('/tmp/pr122-locale21-geo-211751-counts.jsonl')
with out.open('x') as f:f.write(json.dumps({'stage':'checked','items':result},separators=(',',':'))+'\n')
os.chmod(out,0o644)
PY
