#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,re,hashlib,ipaddress,time,datetime as dt,urllib.request,json
from pathlib import Path
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
receipt=json.loads(Path('/var/lib/xj-geo-indexnow/first14.json').read_bytes())
assert receipt['http']==202 and receipt['count']==14
start=receipt['epoch']
pages=["/en/about/brand-platform","/en/capabilities/content-planning-review","/en/capabilities/novel-production/review","/en/capabilities/novel-production/review/local-edit","/en/capabilities/periodic-report-alerts","/en/capabilities/platform-connection","/en/projects/geo-growth/","/zh-cn/about/brand-platform","/zh-cn/capabilities/content-planning-review","/zh-cn/capabilities/novel-production/review","/zh-cn/capabilities/novel-production/review/local-edit","/zh-cn/capabilities/periodic-report-alerts","/zh-cn/capabilities/platform-connection","/zh-cn/projects/geo-growth/"]
assert hashlib.sha256('\n'.join('https://xuanjunai.xin'+x for x in pages).encode()).hexdigest()==receipt['urls_sha256']
paths={p.encode():'p'+str(i+1) for i,p in enumerate(pages)}
paths.update({b'/robots.txt':'robots',b'/sitemap.xml':'map',b'/':'home'})
cfg=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
def read(p):
    return re.findall(r'(?m)^\s*access_log\s+([^;]+);',p.read_text())
host=read(cfg)
parent=read(Path('/etc/nginx/nginx.conf'))
sources={'bingbot':'https://www.bing.com/toolbox/bingbot.json','oai-searchbot':'https://openai.com/searchbot.json','googlebot':'https://developers.google.com/static/search/apis/ipranges/googlebot.json'}
def load(k):
    try:
        with urllib.request.urlopen(sources[k],timeout=6) as r:
            data=json.loads(r.read(500000))
        return k,[ipaddress.ip_network(v) for row in data['prefixes'] for t,v in row.items() if t in ('ipv4Prefix','ipv6Prefix')]
    except Exception:return k,[]
with ThreadPoolExecutor(3) as pool:nets=dict(pool.map(load,sources))
stats={'start':start,'end':int(time.time()),'networks':{k:len(v) for k,v in nets.items()},'logs':[]}
formats={}
for loc in [Path('/etc/nginx/nginx.conf'),cfg]:
    for name,fmt in re.findall(r'(?ms)^\s*log_format\s+(\w+)\s+([^;]+);',loc.read_text()):
        formats[name]=set(re.findall(r'\$(\w+)',fmt))
allowed=set('host server_name remote_addr request_method status request request_uri uri time_iso8601 time_local msec http_user_agent'.split())
seen=set()
for spec in host+parent+['/var/log/nginx/access.log']:
    names=spec.split();loc=names[0]
    if not re.fullmatch(r'/var/log/nginx/[a-zA-Z0-9_.-]+',loc) or loc in seen:continue
    seen.add(loc);f=Path(loc)
    if not f.is_file() or f.resolve()!=f:continue
    fmt=names[1] if len(names)>1 else 'combined'
    items=dict(declared=spec in host,combined=fmt=='combined',knownFields=sorted(formats.get(fmt,set())&allowed))
    counts=Counter()
    hits=Counter()
    with f.open('rb') as stream:
        offset=max(0,f.stat().st_size-8388608)
        stream.seek(offset);items['truncated']=bool(offset)
        if offset:stream.readline()
        for raw in stream:
            counts['lines']+=1
            if b'xuanjunai.xin' in raw:counts['domain']+=1
            if b'GET ' in raw:counts['hasGet']+=1
            if raw.lstrip().startswith(b'{'):counts['json']+=1
            if b'Xuanjun-GEO/' in raw:counts['ownProbe']+=1
            if b'/projects/geo-growth/' in raw:counts['geoPath']+=1
            t=re.search(rb'(\d+/[A-Za-z]+/\d+:\d+:\d+:\d+ [+-]\d{4})',raw)
            u=re.search(rb'(20\d\d-\d\d-\d\d)[ T](\d\d:\d\d:\d\d)(?:\.\d+)?(Z|[+-]\d\d:?\d\d)',raw)
            ep=re.search(rb'\b(1[7-9][0-9]{8})\.\d{3}\b',raw)
            try:
                if t:epoch=int(dt.datetime.strptime(t[1].decode(),'%d/%b/%Y:%H:%M:%S %z').timestamp());counts['local']+=1
                elif u:
                    z=u[3].replace(b':',b'').replace(b'Z',b'+0000')
                    epoch=int(dt.datetime.strptime((u[1]+b' '+u[2]+b' '+z).decode(),'%Y-%m-%d %H:%M:%S %z').timestamp())
                    counts['iso']+=1
                elif ep:epoch=int(ep[1]);counts['epoch']+=1
                else:continue
            except Exception:continue
            if not start<=epoch<=stats['end']:continue
            counts['after']+=1
            req=re.search(rb'(?:^|[\s"|:])(\/[A-Za-z0-9._/-]*)(?:[? "|,]|$)',raw)
            tag=paths.get(req[1]) if req else None
            if not tag:continue
            counts['selected']+=1
            if b'Xuanjun-GEO/' in raw:counts['ownAfter']+=1
            for bot in nets:
                if bot.encode() not in raw.lower():continue
                counts['uaOnly']+=1
                try:ip=ipaddress.ip_address(raw.split()[0].decode())
                except Exception:continue
                if any(ip in n for n in nets[bot]):hits[tag+' '+bot+' candidate']+=1
    items['counts']=dict(counts)
    items['hits']=dict(hits)
    stats['logs'].append(items)
report=dict(stage='checked',state='coverage',current=hashlib.sha256(cfg.read_bytes()).hexdigest(),status=stats)
fd=os.open('/tmp/pr122-locale21-geo-indexnow-50503863356-format.jsonl',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as stream:stream.write(json.dumps(report)+'\n')
PY
