#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib,http.client,json,os,re,ssl,stat,time
from pathlib import Path
from xml.etree import ElementTree
host='xuanjunai.xin'
target={
 "/en/about/brand-platform": "1ebafef3daace7b9b6c250b459928fa87ea0077a95dc0a8a4386a01ee28b4d02",
 "/en/capabilities/content-planning-review": "5e0d30a50f0c42d38140c2e8f60331854d06f7116c465d16c8591cd9c7e0b834",
 "/en/capabilities/novel-production/review": "a8e9048fe230f2a32f5114c0ff019e8301b2aedb5583256e31aff4f93d48c385",
 "/en/capabilities/novel-production/review/local-edit": "ccd6d4ae3e96dcab0cc3bd1917f672399fa8d01a8370ebd67cd7e47743326331",
 "/en/capabilities/periodic-report-alerts": "f55f7a122369e2d5bda6aab35bed7b511038429e7e297d1b1692f6fd1cf89476",
 "/en/capabilities/platform-connection": "7f4fb47f3859959339d3ebc011ef09f3fe5cc03a03f1ab0a7d7066ffa5b48448",
 "/en/projects/geo-growth/": "0d0dfada3660bce3fd7c17964d048c07a85285978c0f09977db0b35492a17bd4",
 "/zh-cn/about/brand-platform": "cce72a475f7e6d7a95f28ac6737b014cee67eca57c4778f8c54854515366d156",
 "/zh-cn/capabilities/content-planning-review": "be850c7e47e0aea73b282b08388245b84dcaa49471bf6ac73aca81b4b1086542",
 "/zh-cn/capabilities/novel-production/review": "2a76664e11b51312b5957880299f42d5ed9aad64e42b1ef3bee8dbe8006101eb",
 "/zh-cn/capabilities/novel-production/review/local-edit": "f8fc56b82a22527ec46c658ab2ac86cbb7850e8558bcd131cca6c6c6564788b7",
 "/zh-cn/capabilities/periodic-report-alerts": "db4a83bfed586ce24dd645aecfcb9460669ae5bdf05918a860678099cf2cd57d",
 "/zh-cn/capabilities/platform-connection": "ff98feba0846ea71432f38d57755bbefc1cbcce79e9a592b13b7462c45106ffa",
 "/zh-cn/projects/geo-growth/": "fc1b6feca6c9ac5388cc8efbc0813c44005ddeca7b1c74004469d2ce255c686e"
}
def require(ok,code):
    if not ok:raise SystemExit(code)
require(len(target)==14 and os.geteuid()==0,10)
folder=Path('/var/lib/xj-geo-indexnow')
folder.mkdir(mode=0o700,exist_ok=True)
require(folder.resolve()==folder and folder.stat().st_uid==0 and folder.stat().st_mode&0o077==0,11)
journal=folder/'first14.json'
ref='PR122-INDEXNOW-PUBLIC-V1'
vault=Path('/var/lib/xj-cloud-release-intake')/ref
keyfile=vault/'key'
def get(path,limit):
    conn=http.client.HTTPSConnection(host,timeout=4)
    try:
        conn.request('GET',path,headers={'User-Agent':'Xuanjun-GEO/1.0'})
        r=conn.getresponse()
        require(r.status==200,13)
        b=r.read(limit+1)
        require(len(b)<=limit,14)
        require(not re.search(r'\b(noindex|none)\b',' '.join(r.headers.get_all('X-Robots-Tag',[])),re.I) or path not in target,15)
        return b
    finally:conn.close()
def submit():
    require(not journal.exists(),16)
    require(keyfile.is_file() and keyfile.resolve()==keyfile and keyfile.stat().st_uid==0 and keyfile.stat().st_size<=256,17)
    key=keyfile.read_text(encoding='utf-8').strip()
    require(re.fullmatch('[a-zA-Z0-9-]{8,128}',key),18)
    require(get('/'+key+'.txt',256).decode('utf-8-sig').strip()==key,19)
    rules=get('/robots.txt',524288).decode('utf-8-sig').splitlines()
    require([s.strip() for s in rules if s.strip()]==['User-agent: *','Allow: /','Sitemap: https://'+host+'/sitemap.xml'],20)
    locs={n.text for n in ElementTree.fromstring(get('/sitemap.xml',8000000)).iter() if n.tag.split('}')[-1]=='loc'}
    urls=['https://'+host+p for p in sorted(target)]
    require(set(urls)<=locs,21)
    for p,h in sorted(target.items()):
        require(hashlib.sha256(get(p,2000000)).hexdigest()==h,22)
    data=json.dumps(dict(host=host,key=key,urlList=urls)).encode()
    record=dict(count=len(urls),urls_sha256=hashlib.sha256('\n'.join(urls).encode()).hexdigest(),epoch=int(time.time()),state='UNCONFIRMED')
    c=http.client.HTTPSConnection('api.indexnow.org',timeout=10)
    try:
        c.connect()
        with journal.open('x') as f:
            json.dump(record,f);f.flush();os.fsync(f.fileno())
        c.request('POST','/indexnow',data,headers={'Content-Type':'application/json; charset=utf-8'})
        status=c.getresponse().status
        record.update(http=status,state={200:'RECEIVED',202:'KEY_CHECK_PENDING'}.get(status,'NOT_ACCEPTED'))
        tmp=folder/'first14.tmp'
        with tmp.open('x') as f:
            json.dump(record,f);f.flush();os.fsync(f.fileno())
        os.replace(str(tmp),str(journal))
        require(status in (200,202),24)
    finally:c.close()
try:submit()
except Exception:raise SystemExit(25)
PY
