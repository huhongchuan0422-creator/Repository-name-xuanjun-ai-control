#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,stat,tempfile,time,shutil,zipfile,concurrent.futures as cf,http.client
from pathlib import Path
pin='517737be70d17e9af335836054c6450db82fde37ff66c957f41a144438a66a8b'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
area=b/'public-deltas'/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=(p/'before').read_bytes();after=(p/'after2').read_bytes()
assert sha(before)=='a70a3e2c3b94b3bfa549e0362ec13070b43acf10a715aaf03a50ac10f2ed4fa9'
assert sha(after)==(p/'ok').read_text()=='d5df59c013daf50e4ec0871c05db1c1c835418453d77782a9759c37c96ba57e1' and conf.read_bytes()==before
assert (b/'current').resolve()==live and shutil.disk_usage(b).free>128*1024**2
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and sha(src.read_bytes())==pin
rows=json.loads(zipfile.ZipFile(src).read('delta.json'))['files']
for r in rows:
    k=r['path'];f=live/'public'/k if r['source'] in ('main','new') else b/'public-deltas'/r['source']/k;g=area/k
    assert g.resolve()==g and g.stat().st_uid==0 and not g.stat().st_mode&0o022
    assert (sha(f.read_bytes()) if f.is_file() else None)==r['before']
    assert sha(g.read_bytes())==r['sha256']
rules=json.loads((p/'routes.json').read_bytes())
events={}
def note(state):
    fd=os.open('/tmp/'+job+'-active.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
    os.fchmod(fd,0o644)
    with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=state,current=sha(conf.read_bytes()),status=events))+'\n')
def reload():
    subprocess.run(['/usr/sbin/nginx','-t'],check=True,timeout=8)
    subprocess.run(['/usr/bin/systemctl','reload','nginx'],check=True,timeout=10)
    time.sleep(1)
def set_conf(expected,new):
    info=conf.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid!=0 or conf.read_bytes()!=expected: raise RuntimeError('CONFIG_DRIFT')
    fd,tmp=tempfile.mkstemp(prefix='.pr122-download-',dir=conf.parent)
    try:
        with os.fdopen(fd,'wb') as o:
            os.fchmod(o.fileno(),stat.S_IMODE(info.st_mode));os.fchown(o.fileno(),info.st_uid,info.st_gid)
            o.write(new);o.flush();os.fsync(o.fileno())
        if conf.read_bytes()!=expected: raise RuntimeError('CONFIG_DRIFT')
        os.replace(tmp,conf)
        d=os.open(conf.parent,os.O_DIRECTORY)
        try: os.fsync(d)
        finally: os.close(d)
    finally:
        if os.path.exists(tmp): os.unlink(tmp)


def get(path):
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Website-Check'})
        res=c.getresponse();buf=res.read(5000001)
        return res,buf
    finally:c.close()
def check(path):
    try:
        for i in range(2):
            try:
                res,buf=get(path)
                ok=res.status==200 and buf==(area/rules['routes'][path]).read_bytes()
                if ok and path.endswith('geo-growth/'):ok='noindex' not in res.getheader('X-Robots-Tag','').lower()
                if ok and not path.endswith(('.xml','/downloads/')):ok=bool(res.getheader('Content-Security-Policy')) and res.getheader('X-Content-Type-Options')=='nosniff'
                if ok:events.pop(path,None);return True
                events[path]=[res.status,sha(buf)[:8]]
            except Exception as e:events[path]=type(e).__name__
            time.sleep(.4)
    except Exception:pass
    return False
preserved=['/downloads/','/fr/downloads/','/global-orbit/','/customer/center/','/customer/projects/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/']
def checkkeep(path):
    r,v=get(path)
    assert r.status==200 and len(v)>100
    return sha(v)
with cf.ThreadPoolExecutor(4) as pool:original=list(pool.map(checkkeep,preserved))
assert get('/customer/center/api/me')[0].status==403
sample=['/sitemap.xml', '/ar/', '/ja/', '/fr/', '/ar/capabilities/content-planning-review/', '/ar/capabilities/novel-production/review/', '/ar/capabilities/novel-production/review/local-edit/', '/ar/capabilities/periodic-report-alerts/', '/ar/capabilities/platform-connection/', '/en/capabilities/content-planning-review', '/en/capabilities/novel-production/review', '/en/capabilities/novel-production/review/local-edit', '/en/capabilities/periodic-report-alerts', '/en/capabilities/platform-connection', '/fr/capabilities/content-planning-review/', '/fr/capabilities/novel-production/review/', '/fr/capabilities/novel-production/review/local-edit/', '/fr/capabilities/periodic-report-alerts/', '/fr/capabilities/platform-connection/', '/zh-cn/capabilities/content-planning-review', '/zh-cn/capabilities/novel-production/review', '/zh-cn/capabilities/novel-production/review/local-edit', '/zh-cn/capabilities/periodic-report-alerts', '/zh-cn/capabilities/platform-connection']
assert all(k in rules['routes'] for k in sample)
assert (b/'current').resolve()==live
try:
    set_conf(before,after)
    reload()
    events['step']='reload'
    until=time.monotonic()+14
    while not check('/fr/capabilities/novel-production/review/'):
        if time.monotonic()>=until:raise RuntimeError('RELOAD_TIMEOUT')
        time.sleep(.7)
    events['step']='check'
    with cf.ThreadPoolExecutor(8) as pool:
        passed=list(pool.map(check,sample))
        misses=[url for url,ok in zip(sample,passed) if not ok]
        if misses:
            time.sleep(1.5)
            assert all(list(pool.map(check,misses)))
        events['step']='preserve' 
        assert list(pool.map(checkkeep,preserved))==original
    events['step']='me'
    assert get('/customer/center/api/me')[0].status==403
    events['step']='private'
    assert get('/downloads/unchecked.exe')[0].status==404
    assert (b/'current').resolve()==live
    events['passed']=len(sample)
    note('verified')
except BaseException as exc:
    events['error']=type(exc).__name__
    if conf.read_bytes()==after:
        set_conf(after,before)
        reload()
    assert conf.read_bytes()==before
    note('rolled_back')
    raise
PY
