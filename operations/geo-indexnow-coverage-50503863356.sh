#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,re,hashlib,ipaddress,time,datetime as dt,urllib.request,json
from pathlib import Path
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
ref='PR122-INDEXNOW-PUBLIC-V1'
vault=Path('/var/lib/xj-cloud-release-intake')/ref
receipt=json.loads(Path('/var/lib/xj-geo-indexnow/first14.json').read_bytes())
assert receipt['http']==202 and receipt['count']==14
start=receipt['epoch']
key=(vault/'key').read_bytes().strip()
assert re.fullmatch(rb'[0-9a-f]{32}',key)
pages=["/en/about/brand-platform","/en/capabilities/content-planning-review","/en/capabilities/novel-production/review","/en/capabilities/novel-production/review/local-edit","/en/capabilities/periodic-report-alerts","/en/capabilities/platform-connection","/en/projects/geo-growth/","/zh-cn/about/brand-platform","/zh-cn/capabilities/content-planning-review","/zh-cn/capabilities/novel-production/review","/zh-cn/capabilities/novel-production/review/local-edit","/zh-cn/capabilities/periodic-report-alerts","/zh-cn/capabilities/platform-connection","/zh-cn/projects/geo-growth/"]
assert hashlib.sha256('\n'.join('https://xuanjunai.xin'+x for x in pages).encode()).hexdigest()==receipt['urls_sha256']
paths={p.encode():'p'+str(i+1) for i,p in enumerate(pages)}
paths.update({b'/'+key+b'.txt':'validation',b'/robots.txt':'robots',b'/sitemap.xml':'map',b'/':'home'})
cfg=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
def read(p):
    return re.findall(r'(?m)^\s*access_log\s+([^;]+);',p.read_text())
host=read(cfg)
parent=read(Path('/etc/nginx/nginx.conf'))
sources={'bingbot':'https://www.bing.com/toolbox/bingbot.json','oai-searchbot':'https://openai.com/searchbot.json','googlebot':'https://developers.google.com/static/crawling/ipranges/common-crawlers.json'}
def load(k):
    try:
        with urllib.request.urlopen(sources[k],timeout=6) as r:
            data=json.loads(r.read(500000))
        return k,[ipaddress.ip_network(v) for row in data['prefixes'] for t,v in row.items() if t in ('ipv4Prefix','ipv6Prefix')]
    except Exception:return k,[]
with ThreadPoolExecutor(3) as pool:nets=dict(pool.map(load,sources))
stats={'start':start,'end':int(time.time()),'networks':{k:len(v) for k,v in nets.items()},'logs':[]}
seen=set()
for spec in host+parent+['/var/log/nginx/access.log']:
    loc=spec.split()[0]
    if not re.fullmatch(r'/var/log/nginx/[a-zA-Z0-9_.-]+',loc) or loc in seen:continue
    seen.add(loc);f=Path(loc)
    if not f.is_file() or f.resolve()!=f:continue
    hits=Counter()
    items=dict(lines=0,timed=0,after=0,selected=0,rawRoute=0,unknownClock=0,declaredOnSite=spec in host,hit=dict())
    with f.open('rb') as stream:
        offset=max(0,f.stat().st_size-8388608)
        stream.seek(offset);items['truncated']=bool(offset)
        if offset:stream.readline()
        for raw in stream:
            items['lines']+=1
            req=re.search(rb'"(GET|HEAD) (/[^ ?"]*)(?:\?[^ "]*)? HTTP/[.0-9]+"\s+(\d{3})',raw)
            tag=paths.get(req[2]) if req else None
            if tag:items['rawRoute']+=1
            t=re.search(rb'\[(\d+/[A-Za-z]+/\d+:[0-9:]+ [+-]\d+)\]',raw)
            try:epoch=int(dt.datetime.strptime(t[1].decode(),'%d/%b/%Y:%H:%M:%S %z').timestamp()) if t else None
            except Exception:epoch=None
            if epoch is None:
                if tag:items['unknownClock']+=1
                continue
            items['timed']+=1
            items['first']=min(items.get('first',epoch),epoch)
            items['last']=max(items.get('last',epoch),epoch)
            if epoch<start:continue
            items['after']+=1
            if not tag:continue
            items['selected']+=1
            rest=raw[req.end():].split(b'"')
            ua=rest[3].lower() if len(rest)>=5 else b''
            try:ip=ipaddress.ip_address(raw.split()[0].decode())
            except Exception:ip=None
            kind='probe' if b'xuanjun-geo/' in ua else 'other'
            for bot in nets:
                match=bot.encode() in ua
                same=ip and any(ip in n for n in nets[bot])
                if match or same:
                    kind=bot+('_matched' if match and same else '_uaOnly' if match else '_networkOnly')
                    break
            if tag=='validation' or kind not in ('probe','other'):
                hits[(tag+' '+kind+' '+req[1].decode()+' '+req[3].decode())]+=1
    items['hit']=dict(hits)
    stats['logs'].append(items)
report=dict(stage='checked',state='coverage',current=hashlib.sha256(cfg.read_bytes()).hexdigest(),status=stats)
fd=os.open('/tmp/pr122-locale21-geo-indexnow-50503863356-coverage.jsonl',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as stream:stream.write(json.dumps(report)+'\n')
PY
