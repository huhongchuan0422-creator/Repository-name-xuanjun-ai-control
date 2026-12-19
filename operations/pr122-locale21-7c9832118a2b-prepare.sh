#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import json,os,hashlib,zipfile,stat,shutil,subprocess,socket,re,time,urllib.request as req,urllib.error
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='7c9832118a2bb45a4e9e0b43cb2039c45e407f5ce167a78e6b0ba9295aeec9b8'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
p.mkdir(mode=0o700,exist_ok=True);assert p.resolve()==p
stage='start'
def note(**kw):
    path='/tmp/'+job+'-plan.jsonl'
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
    os.fchmod(fd,0o644)
    with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=stage,**kw))+'\n')
try:
    src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
    assert src.resolve()==src and sha(src.read_bytes())==pin
    q=zipfile.ZipFile(src)
    meta=json.loads(q.read('delta.json'))
    assert len(meta['files'])==296 and sum(f.file_size for f in q.infolist())<5000000
    b=Path('/var/www/wenwenwenyiyiyi.work')
    live=b/'releases'/'pr122-orbit21-e0ea8925-r2'
    assert (b/'current').resolve()==live
    assert shutil.disk_usage(b).free>128*1024**2
    conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
    content=conf.read_bytes()
    assert sha(content)=='a2f7674058e26dd6e442d50aa3b39f3a5a92d8feafde0c410fa7742ddb12ae4f'
    root=b'    root $xj_locale21_root;'
    assert content.count(root)==1
    stage='extract'
    area=b/'public-deltas'/job
    assert area.resolve()==area
    if not area.exists():area.mkdir();os.chmod(area,0o755)
    assert area.is_dir()
    routes=meta['routes'];aliases=meta['aliases']
    for r in meta['files']:
        k=r['path']
        assert re.fullmatch('[a-z0-9./-]+',k) and '..' not in k and not k.startswith(('/','global-orbit/','customer/center/','customer/workspace/','api/','delivery/'))
        f=live/'public'/k if r['source'] in ('main','new') else b/'public-deltas'/r['source']/k
        assert f.resolve()==f and (sha(f.read_bytes()) if f.is_file() else None)==r['before']
        blob=q.read('public/'+k)
        assert sha(blob)==r['sha256']
        dst=area/k

        assert dst.resolve()==dst
        if not dst.exists():
            os.umask(0o022);dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(blob);os.umask(0o077)
        assert dst.read_bytes()==blob
    assert all(re.fullmatch('/[a-z0-9./-]*',u) and '..' not in u and not u.startswith(('/api/','/customer/center','/customer/workspace','/delivery','/global-orbit','/video')) for u in set(routes)|set(aliases))
    assert set(routes.values())<={r['path'] for r in meta['files']}
    assert set(routes).isdisjoint(aliases) and all(v in routes for v in aliases.values())
    secure='include /etc/nginx/pr122-minimal-cutover/static-security.conf; '
    rule=''.join('\n    location = '+url+' { limit_except GET { deny all; } '+secure+'root '+str(area)+'; try_files /'+k+' =404; }' for url,k in routes.items())
    rule+=''.join('\n    location = '+url+' { '+secure+'return 301 https://xuanjunai.xin'+dest+'$is_args$args; }' for url,dest in aliases.items())
    stage='nginx_test'

    active=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
    known=set(re.findall(r'location\s+=\s+(/[\w./-]*)\s*\{',active))
    dup=known & (set(routes)|set(aliases))

    stage='merge'
    assert '/' in dup
    keep='\n'.join(x for x in rule.splitlines() if x and x.strip().split()[2] not in dup)
    first='map $uri $xj_locale21_root {\n'
    conftext=content.decode();values=''
    for url in sorted(dup):
        rx=r'(?m)^    location = '+re.escape(url)+r' \{ limit_except GET \{ deny all; \} include /etc/nginx/pr122-minimal-cutover/static-security.conf; root /var/www/wenwenwenyiyiyi.work/public-deltas/pr122-locale21-[0-9a-f]+; try_files /([a-z0-9./-]+) =404; \}$'
        hit=re.search(rx,conftext)
        if hit:
            assert url in routes and hit[1]==routes[url]
            conftext=re.sub(rx,lambda m:re.sub('root [^;]+;', 'root '+str(area)+';',m[0]),conftext)
        elif url in routes:
            conftext=re.sub(r'(?m)^    '+re.escape(url)+r' /var/www/wenwenwenyiyiyi.work/public-deltas/pr122-locale21-[0-9a-f]+;\n','',conftext)
            values+='    '+url+' '+str(area)+';\n'
    for slug in ['solutions','labs','capabilities']:
        u='/'+slug+'.html'
        oldline=next((line for line in conftext.splitlines() if line.startswith('    location = '+u+' { limit_except GET { deny all; } ') and 'public-deltas/pr122-locale21-d27a79a0967a;' in line),None)
        if oldline:
            line='    location = '+u+' { '+secure+'return 301 https://xuanjunai.xin/'+slug+'$is_args$args; }'
            conftext=conftext.replace(oldline,line,1)
    assert conftext.count(first)==1
    candidate=conftext.replace(first,first+values,1).replace(root.decode(),root.decode()+'\n'+keep,1).encode()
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
        stage='method';x=get('/fr/downloads/','POST')[0].status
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
