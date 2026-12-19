#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import json,re,os,http.client,concurrent.futures as cf,hashlib,time,xml.etree.ElementTree as ET
from pathlib import Path
name='pr122-locale21-e3316e13d7df'
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
assert hashlib.sha256(conf.read_bytes()).hexdigest()=='f90f7aa9c73ae6a27a142f84e12a471132d66c35274eedbe2e18fb69f60a9b7e'
host='xuanjunai.xin';origin='https://'+host
c=http.client.HTTPSConnection(host,timeout=4);c.request('GET','/sitemap.xml');r=c.getresponse()
assert r.status==200
urls=[e.text for e in ET.fromstring(r.read(1000000)).iter('{http://www.sitemaps.org/schemas/sitemap/0.9}loc')]
c.close()
assert len(urls)==len(set(urls))==1253
assert all(u.startswith(origin+'/') and re.fullmatch(r'/[a-z0-9./-]*',u[len(origin):]) and '..' not in u for u in urls)
skip=[u for u in urls if re.search('/(short-drama|animation)$',u)]
assert len(skip)==4
keys=[u[len(origin):] for u in urls if u not in skip]
assert not any(u.startswith(('/api/','/customer/','/delivery/','/video')) for u in keys)
def check(paths):
    c=http.client.HTTPSConnection(host,timeout=3)
    results={}
    for path in paths:
        for i in range(2):
            try:
                c.request('GET',path,headers={'User-Agent':'Xuanjun-Web-Release/1.0'})
                r=c.getresponse();raw=r.read(1000001).decode()
                assert r.status==200 and len(raw)<1000000,'http'
                h=raw.split('</head>')[0]
                assert 'noindex' not in (r.getheader('X-Robots-Tag','')+h).lower(),'robots'
                assert 'rel="canonical" href="'+origin+path+'"' in h,'canonical'
                alts=dict(re.findall(r'<link rel="alternate" hreflang="([^"]+)" href="https://xuanjunai.xin([^"]+)"',h))
                default=alts.pop('x-default',None)
                assert len(alts)==21 and len(set(alts.values()))==21,'alternates'
                n=re.search(r'<nav[^>]*(?:primary-nav|xj-sections)[^>]*>(.*?)</nav>',raw,re.S)
                if n:
                    links=re.findall(r'href="([^"]+)"',n[1])
                    assert len(links)==len(set(links)) and '/acceptance/' not in n[1],'duplicate'
                assert 'language-unavailable' not in raw,'language'
                results[path]=list(alts.values())+[default];break
            except Exception as e:
                c.close()
                results[path]=str(e)[:32] if type(e) is AssertionError else type(e).__name__
    c.close();return results
with cf.ThreadPoolExecutor(5) as pool:data={k:v for d in pool.map(check,[keys[i::5] for i in range(5)]) for k,v in d.items()}
bad={k:v for k,v in data.items() if not isinstance(v,list)}
broken=[(k,v) for k,vs in data.items() if isinstance(vs,list) for v in vs[:-1] if v not in data or not isinstance(data[v],list) or k not in data[v]]
report=dict(stage='checked',state='reviewed',status=dict(checked=len(keys),excluded=len(skip),failures=len(bad),examples=list(bad.items())[:6],links=sum(len(v)-1 for v in data.values() if isinstance(v,list)),reverse_errors=len(broken),reverse_sample=broken[:3]))
fd=os.open('/tmp/'+name+'-audit.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as f:f.write(json.dumps(report)+'\n')
assert not bad and not broken
PY
