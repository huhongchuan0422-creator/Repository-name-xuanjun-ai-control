#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,stat,tempfile,time,shutil,zipfile,concurrent.futures as cf,http.client
from pathlib import Path
pin='1b2cd04ad3635230212d62a826de2c095519195c27dc0e1f8f619dd5d4ea166f'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
area=b/'public-deltas'/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
before=(p/'before').read_bytes();after=(p/'after2').read_bytes()
assert sha(before)=='6a92b29604f39924eb70e3b46d65e9139bba9b66c545f21ddd9f085091cd9dbe'
assert sha(after)==(p/'ok').read_text() and conf.read_bytes()==before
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
home='pr122-locale21-3ce01eba9ee1'
hr=json.loads((p.parent/home/'routes.json').read_bytes())['routes']
hz=Path('/srv/xj-shanghai-publish/registered-incoming/ops-3ce01eba9ee167c9d0a98e6f13a525c63f9235569c61c10a7c67e155f154b438.zip')
assert sha(hz.read_bytes())==hz.stem[4:]
with zipfile.ZipFile(hz) as z:
    for k in hr.values():assert (area.parent/home/k).read_bytes()==z.read('public/'+k)
def data(path):
    if path in hr:return (area.parent/home/hr[path]).read_bytes()
    return (area/rules['routes'][path]).read_bytes()
events={}
def note(state):
    fd=os.open('/tmp/'+job+'-active5.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
    os.fchmod(fd,0o644)
    with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=state,current=sha(conf.read_bytes()),status=events))+'\n')
import signal
pid=int(Path('/run/nginx.pid').read_text())
def reload():
    assert pid>1 and Path('/proc/%d/exe'%pid).resolve()==Path('/usr/sbin/nginx').resolve()
    assert Path('/proc/%d/cmdline'%pid).read_bytes().startswith(b'nginx: master')
    os.kill(pid,signal.SIGHUP)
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


import ssl
tls=ssl.create_default_context()
def get(path):
    import socket
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4,context=tls)
    c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=4)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Website-Check'})
        res=c.getresponse();buf=res.read(5000001)
        return res,buf
    finally:c.close()
def check(path):
    try:
        for i in range(2):
            try:
                res,buf=get(path if not i else path+'?version='+pin[:12])
                ok=res.status==200 and buf==data(path)
                if ok and path.endswith('geo-growth/'):ok='noindex' not in res.getheader('X-Robots-Tag','').lower()
                if ok and not path.endswith(('.xml','/downloads/')):ok=bool(res.getheader('Content-Security-Policy')) and res.getheader('X-Content-Type-Options')=='nosniff'
                if ok:events.pop(path,None);return True
                events[path]=[res.status,sha(buf)[:8],sha(data(path))[:8],bool(res.getheader('Content-Security-Policy')),res.getheader('X-Content-Type-Options')=='nosniff']
            except Exception as e:events[path]=type(e).__name__
            time.sleep(.4)
    except Exception:pass
    return False

preserved=['/global-orbit/','/customer/center/']
def checkkeep(path):
    r,v=get(path)
    assert r.status==200 and len(v)>100
    return sha(v)
with cf.ThreadPoolExecutor(4) as pool:original=list(pool.map(checkkeep,preserved))
assert get('/customer/center/api/me')[0].status==403
sample=['/zh-cn/projects/geo-growth/','/en/projects/geo-growth/','/zh-cn/guides/faq','/en/guides/scenarios','/fr/solutions/creative-digital-content/short-drama/','/ar/solutions/creative-digital-content/animation/','/en/search','/zh-cn/search','/zh-cn/marketplace/','/fr/contact/','/sitemap.xml','/capabilities','/zh-cn/capabilities/customer-consulting-followup']+[u for u in rules['routes'] if u.startswith('/assets/')]
assert all(k in rules['routes'] for k in sample)
sample+=list(hr)
assert (b/'current').resolve()==live
try:
    assert Path('/proc/%d/cmdline'%pid).read_bytes().startswith(b'nginx: master')
    set_conf(before,after)
    reload()
    events['step']='reload';events['switched']=round(time.time())
    until=time.monotonic()+37
    while not check('/zh-cn/projects/geo-growth/'):
        if time.monotonic()>=until:raise RuntimeError('RELOAD_TIMEOUT')
        time.sleep(.7)
    events['wait']=round(time.monotonic()-until+37);events['step']='check'
    with cf.ThreadPoolExecutor(3) as pool:
        passed=list(pool.map(check,sample))
        misses=[url for url,ok in zip(sample,passed) if not ok]
        if misses:
            time.sleep(1.5)
            assert all(list(pool.map(check,misses)))
        for u,t in rules['aliases'].items():
            if u.endswith('/about/contact') or u.startswith('/zh-cn/'):
                r,_=get(u+'?from=qa')
                assert r.status==301 and r.getheader('Location')=='https://xuanjunai.xin'+t.replace('#','?from=qa#')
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
    import traceback
    events['error']=[type(exc).__name__,traceback.extract_tb(exc.__traceback__)[-1].lineno]
    note('reverting')
    if conf.read_bytes()==after:
        set_conf(after,before)
        reload()
    assert conf.read_bytes()==before

    import sys
    if events.get('step')=='check':
        for k,v in events.items():
            if k.startswith('/'):
                sys.exit(31 if isinstance(v,list) and v[1]==v[2] else 32 if k.startswith('/assets/') else 33 if k in hr else 34 if 'creative-digital' in k else 35)
    sys.exit({'reload':21,'preserve':22,'me':23,'private':24,'check':26}.get(events.get('step'),25))
PY
