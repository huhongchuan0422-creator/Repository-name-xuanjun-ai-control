#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import json,datetime as dt,hashlib,os,ipaddress,re,urllib.request,subprocess
from pathlib import Path
cfg=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
read=lambda s:re.findall(r'(?m)^\s*access_log\s+([^;]+);',s)
host=read(cfg.read_text());main=read(Path('/etc/nginx/nginx.conf').read_text())
d={'stage':'checked','state':'coverage','status':{'vhostCount':len(host),'vhostOff':sum(x=='off' for x in host),'parentCount':len(main),'parentOff':sum(x=='off' for x in main)}}
seen=set()
paths=['/robots.txt','/sitemap.xml','/','/about','/zh-cn/about/brand-platform','/en/about/brand-platform','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/']
start=dt.datetime(2026,12,19,9,19,3,tzinfo=dt.timezone.utc)
nets=[]
try:
    with urllib.request.urlopen('https://openai.com/searchbot.json',timeout=6) as r:
        nets=[ipaddress.ip_network(x['ipv4Prefix']) for x in json.load(r)['prefixes'] if 'ipv4Prefix' in x]
except Exception:pass
d['status']['nets']=len(nets)
hits={}
for line in host+main+['/var/log/nginx/access.log']:
    loc=line.split()[0]
    if not re.fullmatch('/var/log/nginx/[A-Za-z0-9_.-]+',loc) or loc in seen:continue
    seen.add(loc);f=Path(loc)
    if not f.is_file() or f.is_symlink():continue
    items=dict(lines=0,parsed=0,probe=0,selected=0,ua=0)
    with f.open('rb') as fp:
        pos=max(0,f.stat().st_size-8388608)
        items['limited']=bool(pos);fp.seek(pos)
        for raw in fp:
            items['lines']+=1
            if b'Xuanjun-GEO/' in raw:items['probe']+=1
            m=re.search(rb'\[([0-9]+/[A-Za-z]+/[0-9]+:[0-9:]+ [+-][0-9]+)\].*?"(?:GET|HEAD) (/[^ ?]*)(?:\?[^ ]*)? HTTP/[.0-9]+" ([0-9]{3})',raw)
            if not m:continue
            try:stamp=int(dt.datetime.strptime(m[1].decode(),'%d/%b/%Y:%H:%M:%S %z').timestamp())
            except ValueError:continue
            items['parsed']+=1;items['first']=min(items.get('first',stamp),stamp);items['last']=max(items.get('last',stamp),stamp)
            u=m[2].decode('ascii','ignore')
            if stamp<start.timestamp() or u not in paths:continue
            items['selected']+=1
            if b'oai-searchbot' not in raw.lower().split(b'HTTP/',1)[-1]:continue
            items['ua']+=1
            try:good=any(ipaddress.ip_address(raw.split()[0].decode()) in net for net in nets)
            except ValueError:good=False
            key=str(paths.index(u))+'-'+m[3].decode()+('-network' if good else '-unverified')
            row=hits.setdefault(key,[0,stamp,stamp]);row[0]+=1;row[1]=min(row[1],stamp);row[2]=max(row[2],stamp)
    d['status']['file'+str(len(seen))]=items
d['status']['hits']=hits
fd=os.open('/tmp/pr122-locale21-7c9832118a2b-coverage.jsonl',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as out:out.write(json.dumps(d)+'\n')
PY
