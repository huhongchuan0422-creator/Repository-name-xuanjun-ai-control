#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import hashlib,json,os,subprocess,stat,tempfile,time,shutil,zipfile,concurrent.futures as cf,http.client
from pathlib import Path
pin='0b622c7e06588da12ff630d01273813e07600710d991b877562fd7665178d0c0'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
sha=lambda b:hashlib.sha256(b).hexdigest()
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
area=b/'public-deltas'/job
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
import sys,traceback
def report(t,v,tb):
    line=traceback.extract_tb(tb)[0].lineno
    sys.exit(30+line)
sys.excepthook=report
before=(p/'before').read_bytes();after=(p/'after2').read_bytes()
assert sha(before)=='2a1df0fa54125868e21c2861de85e7413a191935633ddf45193356f6b62184df'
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
events={}
def note(state):
    fd=os.open('/tmp/'+job+'-active3.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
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
def request_page(path):
    import socket
    c=http.client.HTTPSConnection('xuanjunai.xin',timeout=4,context=tls)
    c._create_connection=lambda *a,**k:socket.create_connection(('127.0.0.1',443),timeout=8)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache','User-Agent':'Mozilla/5.0 Xuanjun-Website-Check'})
        res=c.getresponse();buf=res.read(5000001)
        return res,buf
    finally:c.close()
def get(path):
    for n in range(3):
        try:
            response=request_page(path)
            if response[0].status<500 or n==2:return response
        except (TimeoutError,ConnectionError,http.client.HTTPException):
            if n==2:raise
        time.sleep(.6)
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
            time.sleep(.7)
    except Exception:pass
    return False
preserved=['/','/zh-cn/','/global-orbit/','/customer/center/','/marketplace/']
def checkkeep(path):
    r,v=get(path)
    assert r.status==200 and len(v)>100
    return sha(v)
with cf.ThreadPoolExecutor(3) as pool:original=list(pool.map(checkkeep,preserved))
assert get('/customer/center/api/me')[0].status==403
sample=[x for x in rules['routes'] if x.endswith('/tiers/') or x.startswith(('/assets/','/zh-cn/','/en/'))]
assert all(k in rules['routes'] for k in sample)
assert (b/'current').resolve()==live
try:
    assert Path('/proc/%d/cmdline'%pid).read_bytes().startswith(b'nginx: master')
    set_conf(before,after)
    reload()
    events['step']='reload';events['pid_ok']=True
    until=time.monotonic()+145
    while not check('/zh-cn/ecosystem/tiers/'):
        if time.monotonic()>=until:raise RuntimeError('RELOAD_TIMEOUT')
        time.sleep(1.0)
    events['step']='check'
    with cf.ThreadPoolExecutor(2) as pool:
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
    for u,v in rules['aliases'].items():
        if u not in ['/index.html','/ecosystem/tiers/index.html','/zh-cn/ecosystem/tiers/index.html','/en/ecosystem/tiers/index.html','/marketplace/index.html','/zh-cn/marketplace/index.html','/en/marketplace/index.html','/zh-cn/solutions/content-operations/index.html']:continue
        res,_=get(u+'?test=1')
        assert res.status==301 and res.getheader('Location')=='https://xuanjunai.xin'+(v.replace('#','?test=1#') if '#' in v else v+'?test=1')
    events['passed']=len(sample)
    events['seconds']=round(time.monotonic()-until+145)
    note('verified')
except BaseException as exc:
    import traceback
    events['line']=traceback.extract_tb(exc.__traceback__)[-1].lineno
    f=Path('/var/log/nginx/error.log')
    if f.is_file():
        with f.open('rb') as fin:
            fin.seek(max(0,f.stat().st_size-10000));last=fin.read()
            events['nginx']={name:last.count(name.encode()) for name in ['emerg','alert','reconfiguring','failed','memory','worker process','could not build']}
    events['error']=type(exc).__name__
    if conf.read_bytes()==after:
        set_conf(after,before)
        reload()
    assert conf.read_bytes()==before
    note('rolled_back')
    raise
PY
