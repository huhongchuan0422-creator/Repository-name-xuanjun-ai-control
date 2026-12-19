#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import ipaddress,datetime as dt,hashlib,json,os,re,shutil,urllib.request
from pathlib import Path
cfg=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
c=cfg.read_bytes()
d={'stage':'checked','current':hashlib.sha256(c).hexdigest(),'state':'readback','status':{'freeMiB':shutil.disk_usage('/var/www').free//1048576}}
routes=['/robots.txt','/sitemap.xml','/','/about','/zh-cn/about/brand-platform','/en/about/brand-platform','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/']
start=dt.datetime(2026,12,19,9,19,3,tzinfo=dt.timezone.utc)
try:
    data=json.load(urllib.request.urlopen('https://openai.com/searchbot.json',timeout=7))
    nets=[ipaddress.ip_network(n['ipv4Prefix']) for n in data['prefixes'] if 'ipv4Prefix' in n]
except Exception:nets=[]
d['status']['ranges']=len(nets)
logs=set(re.findall(rb'(?m)^\s*access_log\s+(/var/log/nginx/[\w.-]+)',c))
if not logs:logs.add(b'/var/log/nginx/access.log')
d['status']['files']=0;d['status']['limited']=False;d['status']['parsed']=0
counts={}
for raw in logs:
    f=Path(raw.decode())
    if not f.is_file() or f.is_symlink():continue
    d['status']['files']+=1
    with f.open('rb') as fp:
        pos=max(f.stat().st_size-16777216,0);fp.seek(pos)
        if pos:d['status']['limited']=True
        for line in fp:
            m=re.search(rb'\[([^\]]+)\] "(?:GET|HEAD) (/[^ ?]*)(?:\?[^ ]*)? HTTP/\S+" ([0-9]{3})',line)
            if not m:continue
            url=m[2].decode('ascii','ignore')
            if url not in routes:continue
            try:ts=dt.datetime.strptime(m[1].decode(),'%d/%b/%Y:%H:%M:%S %z')
            except ValueError:continue
            if ts<start:continue
            d['status']['parsed']+=1
            if b'oai-searchbot' not in line.lower().split(b'"')[-2].lower():continue
            try:verified=any(ipaddress.ip_address(line.split()[0].decode()) in n for n in nets)
            except Exception:verified=False
            key=str(routes.index(url))+'-'+m[3].decode()+('-confirmed' if verified else '-unconfirmed')
            t=int(ts.timestamp());item=counts.setdefault(key,[0,t,t]);item[0]+=1;item[1]=min(t,item[1]);item[2]=max(t,item[2])
d['status']['hits']=counts
d['status']['newAreas']={l:[k for k in ['downloads','about/brand-platform'] if (Path('/var/www/wenwenwenyiyiyi.work/current/public')/l/k/'index.html').is_file()] for l in 'ar bn de es fr hi id it ja ko nl pl pt ru th tr uk vi zh-hant'.split() if (Path('/var/www/wenwenwenyiyiyi.work/current/public')/l).is_dir()}
fd=os.open('/tmp/pr122-locale21-d27a79a0967a-bots.jsonl',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644);os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as o:o.write(json.dumps(d)+'\n')
PY
