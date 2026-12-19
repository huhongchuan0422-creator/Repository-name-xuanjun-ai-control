#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,stat,tempfile,time,shutil,zipfile,concurrent.futures as cf,http.client
from pathlib import Path
pin='c65fb1721c122d2bfb48bdba564ef4823606eb5b2fda77f48ffb0b2a78a24811'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
area=b/'public-deltas'/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=(p/'before').read_bytes();after=(p/'after2').read_bytes()
assert sha(before)=='09cc99a7f814235b7f84915b45f1361216a8dd6999420f725e7321b9d2c8ee24'
assert sha(after)==(p/'ok').read_text()=='1910b9fdc61a2f141f5a9691fbd647dd829cb71de1a7aa2d5afe475e9f8670d3' and conf.read_bytes()==before
assert (b/'current').resolve()==live and shutil.disk_usage(b).free>128*1024**2
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and sha(src.read_bytes())==pin
rows=json.loads(zipfile.ZipFile(src).read('delta.json'))['files']
for r in rows:
    k=r['path'];f=live/'public'/k;g=area/k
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
                if ok and not path.endswith('.xml'):ok=bool(res.getheader('Content-Security-Policy')) and res.getheader('X-Content-Type-Options')=='nosniff'
                if ok:return True
                events[path]=[res.status,sha(buf)[:8]]
            except Exception as e:events[path]=type(e).__name__
            time.sleep(.4)
    except Exception:pass
    return False
preserved=['/global-orbit/','/downloads/','/en/downloads/','/customer/center/']
def checkkeep(path):
    r,v=get(path)
    assert r.status==200 and len(v)>100
    return sha(v)
with cf.ThreadPoolExecutor(4) as pool:original=list(pool.map(checkkeep,preserved))
assert get('/customer/center/api/me')[0].status==403
sample=['/','/sitemap.xml','/zh-cn/','/en/','/fr/','/ar/','/marketplace/','/fr/marketplace/','/zh-cn/marketplace/','/en/marketplace/','/zh-cn/projects/geo-growth/','/en/projects/geo-growth/','/ja/projects/geo-growth/','/fr/solutions/customer-service-sales/','/en/solutions/customer-service-sales','/guides/buying-fees','/zh-cn/guides/integration-use','/de/capabilities/approval-task-routing/']
sample+=[u for u in rules['routes'] if u.startswith('/assets/')]
assert all(k in rules['routes'] for k in sample)
assert (b/'current').resolve()==live
try:
    set_conf(before,after)
    reload()
    with cf.ThreadPoolExecutor(8) as pool:
        assert all(list(pool.map(check,sample)))
        assert list(pool.map(checkkeep,preserved))==original
    assert get('/customer/center/api/me')[0].status==403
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
