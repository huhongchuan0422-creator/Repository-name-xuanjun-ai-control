#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import json,os,hashlib,zipfile,stat,shutil,subprocess,socket,re,time,urllib.request as req,urllib.error
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='d27a79a0967a1a6117a3295af78911c9262608e99c60972df58e1edee46b442a'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
assert p.resolve()==p and p.is_dir()
stage='start'
def note(**kw):
    path='/tmp/'+job+'-plan2.jsonl'
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
    os.fchmod(fd,0o644)
    with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=stage,**kw))+'\n')
try:
    src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
    assert src.resolve()==src and sha(src.read_bytes())==pin
    q=zipfile.ZipFile(src)
    meta=json.loads(q.read('delta.json'))
    assert len(meta['files'])==252 and sum(f.file_size for f in q.infolist())<5000000
    b=Path('/var/www/wenwenwenyiyiyi.work')
    live=b/'releases'/'pr122-orbit21-e0ea8925-r2'
    assert 'pr122-orbit21-e0ea8925-r2'=='pr122-orbit21-e0ea8925-r2' and (b/'current').resolve()==live
    assert shutil.disk_usage(b).free>128*1024**2
    conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
    content=conf.read_bytes()
    assert sha(content)=='1910b9fdc61a2f141f5a9691fbd647dd829cb71de1a7aa2d5afe475e9f8670d3'
    root=b'    root $xj_locale21_root;'
    assert content.count(root)==1
    stage='extract'
    area=b/'public-deltas'/job
    assert area.resolve()==area
    assert area.is_dir()
    routes=meta['routes'];aliases=meta['aliases']
    for r in meta['files']:
        k=r['path']
        assert re.fullmatch('[a-z0-9./-]+',k) and '..' not in k and not k.startswith(('/','global-orbit/','customer/center/','customer/workspace/','api/','delivery/','downloads/','en/downloads/'))
        f=b/'public-deltas'/'pr122-locale21-c65fb1721c12'/k if k=='index.html' else live/'public'/k
        assert f.resolve()==f and (sha(f.read_bytes()) if f.is_file() else None)==r['before']
        blob=q.read('public/'+k)
        assert sha(blob)==r['sha256']
        dst=area/k

        assert dst.resolve()==dst and dst.read_bytes()==blob
    assert all(re.fullmatch('/[a-z0-9./-]*',u) and '..' not in u and not u.startswith(('/api/','/customer/center','/customer/workspace','/delivery','/global-orbit','/video','/downloads')) for u in set(routes)|set(aliases))
    assert set(routes.values())<={r['path'] for r in meta['files']}
    assert set(routes).isdisjoint(aliases) and all(v in routes for v in aliases.values())
    secure='include /etc/nginx/pr122-minimal-cutover/static-security.conf; '
    rule=''.join('\n    location = '+url+' { limit_except GET { deny all; } '+secure+'root '+str(area)+'; try_files /'+k+' =404; }' for url,k in routes.items())
    rule+=''.join('\n    location = '+url+' { '+secure+'return 301 https://xuanjunai.xin'+dest+'$is_args$args; }' for url,dest in aliases.items())
    stage='nginx_test'

    active=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
    known=set(re.findall(r'location\s+=\s+(/[\w./-]*)\s*\{',active))
    dup=known & (set(routes)|set(aliases))
    stage='mapping '+str(len(dup))
    assert '/' in dup and all(not u.startswith(('/customer/center','/customer/workspace')) for u in dup)
    stand=rule
    keep='\n'.join(x for x in rule.splitlines() if x and x.strip().split()[2] not in dup)
    values=''.join('    '+url+' '+str(area)+';\n' for url in sorted(dup))

    first=b'map $uri $xj_locale21_root {\n'
    oldroot=b'    / /var/www/wenwenwenyiyiyi.work/public-deltas/pr122-locale21-c65fb1721c12;\n'
    stage+=' root '+str(content.count(first))+' '+str(content.count(oldroot))
    assert content.count(first)==1 and content.count(oldroot)==1
    candidate=content.replace(oldroot,b'').replace(first,first+values.encode(),1).replace(root,root+b'\n'+keep.encode(),1)
    (p/'routes.json').write_text(json.dumps({'routes':routes,'aliases':aliases,'dups':sorted(dup)}))
    (p/'before').write_bytes(content)
    (p/'after2').write_bytes(candidate)
    main=Path('/etc/nginx/nginx.conf').read_text()
    pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
    assert len(re.findall(pattern,main))==1
    includes='\n'.join('    include '+str(p/'after2' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
    (p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
    test=subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,text=True)
    if test.returncode:
        m=re.search(r'(duplicate location "[a-z0-9./-]+"|unknown "[a-z_]+" variable|duplicate "[a-z_]+" directive|open\(\) "[^"]+static-security.conf" failed)',test.stderr)
        raise ValueError(m[1] if m else 'config')
    stage='loopback'
    sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close()
    cfg=p/'isolated.conf'
    cfg.write_text('error_log stderr; pid '+str(p/'test.pid')+'; events {} http { access_log off; include /etc/nginx/mime.types; server { listen 127.0.0.1:'+str(port)+'; root '+str(live/'public')+'; '+rule+' } }')
    check=subprocess.run(['/usr/sbin/nginx','-p',str(p)+'/', '-c',str(cfg),'-t'],capture_output=True,text=True)
    if check.returncode:raise ValueError(check.stderr.splitlines()[0][:90])
    proc=subprocess.Popen(['/usr/sbin/nginx','-p',str(p)+'/', '-c',str(cfg),'-g','daemon off;'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
        time.sleep(.5)
        import http.client
        h=http.client.HTTPConnection('127.0.0.1',port,timeout=3)
        def get(u,method='GET'):
            h.request(method,u);res=h.getresponse()
            return res,res.read()
        for url,k in routes.items():
            stage='get '+url
            res,data=get(url)
            assert res.status==200 and data==(area/k).read_bytes()
            assert res.getheader('X-Content-Type-Options')=='nosniff' and res.getheader('Content-Security-Policy')
        for url,dest in aliases.items():
            stage='alias '+url
            res,_=get(url+'?ref=live')
            assert res.status==301 and res.getheader('Location')=='https://xuanjunai.xin'+dest+'?ref=live'
        stage='method';x=get('/','POST')[0].status
        if x!=403:raise ValueError(str(x))
        stage='missing';x=get('/ar/not-listed')[0].status
        if x!=404:raise ValueError(str(x))
    finally:
        if proc.poll() is None:proc.terminate()
        proc.wait(timeout=5)
    assert conf.read_bytes()==content and (b/'current').resolve()==live
    (p/'ok').write_text(sha(candidate))
    stage='passed'
    note(status=[len(routes),len(aliases),sha(candidate)],public=sorted(dup)[:12])
except BaseException as e:
    note(status=str(e)[:90] if isinstance(e,ValueError) else type(e).__name__)
    raise
PY
