#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import json,os,hashlib,zipfile,shutil,subprocess,socket,re,time
from pathlib import Path
sha=lambda b:hashlib.sha256(b).hexdigest()
pin='f2559e692245622e46add3f6baa0f1c1af7a4ed695ab589cbe364b8dc5c66d91'
job='pr122-locale21-'+pin[:12]
p=Path('/var/lib/xj-cloud-release-intake')/job
p.mkdir(mode=0o700,exist_ok=True);assert p.resolve()==p
stage='start'
def note(**kw):
    path='/tmp/'+job+'-plan4.jsonl'
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
    os.fchmod(fd,0o644)
    with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state=stage,**kw))+'\n')
try:
    src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
    assert src.resolve()==src and sha(src.read_bytes())==pin
    q=zipfile.ZipFile(src)
    meta=json.loads(q.read('delta.json'))
    assert len(meta['files'])==24 and sum(f.file_size for f in q.infolist())<1363729
    b=Path('/var/www/wenwenwenyiyiyi.work')
    live=b/'releases'/'pr122-orbit21-e0ea8925-r2'
    assert (b/'current').resolve()==live
    assert shutil.disk_usage(b).free>128*1024**2
    conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
    original=content=conf.read_bytes()
    previous=Path('/var/lib/xj-cloud-release-intake/pr122-locale21-8dbd1e1823da')
    prior=(previous/'after2').read_bytes()
    assert sha(prior)==(previous/'ok').read_text()
    targets=set(meta['routes'])
    assert len(targets)==24 and not meta['aliases']
    assert all(u.endswith('/marketplace/') or u.startswith(('/assets/market-saas-','/assets/market-controls-')) for u in targets)
    def scope(data):
        return [line for line in data.splitlines() if any((' '+u+' ').encode() in line for u in targets)]
    assert scope(content)==scope(prior)
    assert all(any((' '+u+' ').encode() in line for line in scope(prior)) for u in targets if u.endswith('/marketplace/'))
    (p/'saas-base').write_text(sha(content))
    root=b'    root $xj_locale21_root;'
    assert content.count(root)==1
    area=b/'public-deltas'/job
    assert area.resolve()==area
    if not area.exists():area.mkdir();os.chmod(area,0o755)
    assert area.is_dir()
    routes=meta['routes'];aliases=meta['aliases']
    for r in meta['files']:
        k=r['path']
        assert re.fullmatch('[a-z0-9./-]+',k) and '..' not in k and (k=='delivery/index.html' or not k.startswith(('/','global-orbit/','customer/center/','customer/workspace/','api/','delivery/')))
        stage=k
        f=live/'public'/k if r['source'] in ('main','new') else b/'public-deltas'/r['source']/k
        assert f.resolve()==f and (sha(f.read_bytes()) if f.is_file() else None)==r['before']
        blob=q.read('public/'+k)
        assert sha(blob)==r['sha256']
        dst=area/k

        assert dst.resolve()==dst
        if not dst.exists():
            os.umask(0o022);dst.parent.mkdir(parents=True,exist_ok=True);dst.write_bytes(blob);os.umask(0o077)
        assert dst.read_bytes()==blob
    assert all(re.fullmatch('/[a-z0-9./-]*',u) and '..' not in u and not u.startswith(('/api/','/customer/center','/customer/workspace','/delivery','/global-orbit','/video')) for u in (set(routes)|set(aliases))-{'/delivery/','/delivery/cases.html'})
    assert set(routes.values())<={r['path'] for r in meta['files']}
    assert set(routes).isdisjoint(aliases)
    secure='include /etc/nginx/pr122-minimal-cutover/static-security.conf; '
    lines={u:'    location = '+u+' { limit_except GET { deny all; } '+secure+'root '+str(area)+'; try_files /'+k+' =404; }' for u,k in routes.items()}
    rule='\n'.join(lines.values())
    redirect='map $uri $xj_merged {\n default "";\n'
    for u,v in aliases.items():
        dest,sep,frag=v.partition('#')
        assert dest.startswith('/zh-cn/') and dest not in aliases and (not frag or re.fullmatch('[a-z0-9-]+',frag))
        redirect+=' '+u+' "https://xuanjunai.xin'+dest+'$is_args$args'+sep+frag+'";\n'
    redirect+='}\n'
    checkred='    if ($xj_merged) { return 301 $xj_merged; }\n'
    active=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
    if 'map_hash_bucket_size' not in active:redirect='map_hash_bucket_size 256;\n'+redirect
    dup=set(re.findall(r'location\s+=\s+(/[\w./-]*)\s*\{',active))&set(routes)
    first='map $uri $xj_locale21_root {\n'
    conftext=content.decode()
    assert conftext.count(first)==1
    covered=set()
    def swap(m):
        u=m[1]
        if u not in dup:return m[0]
        assert 'static-security.conf;' in m[0] and 'try_files /' in m[0] and ' =404;' in m[0] and 'limit_except GET' in m[0],u
        covered.add(u)
        return lines[u]
    conftext=re.sub(r'(?m)^    location = (/\S*) \{ .*?root /var/www/\S+/public-deltas/.*$',swap,conftext)
    mapped=dup-covered
    conftext=re.sub(r'(?m)^    (/\S*) /var/www/\S+/public-deltas/\S+;\n',lambda m:'' if m[1] in mapped else m[0],conftext)
    values=''.join('    '+u+' '+str(area)+';\n' for u in sorted(mapped))
    keep='\n'.join(lines[u] for u in routes if u not in dup)
    marker='map $uri $xj_merged {\n'
    assert conftext.count(marker)==1
    for u,v in aliases.items():
        conftext=re.sub(r'(?m)^\s*'+re.escape(u)+r'\s+[^;\n]+;\n','',conftext).replace('https://xuanjunai.xin'+u+'$is_args$args','https://xuanjunai.xin'+(v if '#' not in v else u)+'$is_args$args')
    conftext=conftext.replace(marker,marker+redirect.split('default "";\n')[1].split('}\n')[0],1)
    candidate=conftext.replace(first,first+values,1).replace(root.decode(),root.decode()+'\n'+keep,1).encode()
    (p/'routes.json').write_text(json.dumps({'routes':routes,'aliases':aliases,'dups':sorted(dup)}))
    (p/'before').write_bytes(original)
    (p/'after2').write_bytes(candidate)
    stage='config'
    main=Path('/etc/nginx/nginx.conf').read_text()
    pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
    assert len(re.findall(pattern,main))==1
    includes='\n'.join('    include '+str(p/'after2' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
    (p/'full.conf').write_text(re.sub(pattern,lambda _:includes,main))
    test=subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'full.conf')],capture_output=True,text=True)
    if test.returncode:raise ValueError(next((x for x in ('duplicate location','map_hash','unknown','invalid','emerg') if x in test.stderr),'syntax'))
    stage='loopback'
    sock=socket.socket();sock.bind(('127.0.0.1',0));port=sock.getsockname()[1];sock.close()
    cfg=p/'isolated.conf'
    cfg.write_text('error_log stderr; pid '+str(p/'test.pid')+'; events {} http { map_hash_bucket_size 256; access_log off; include /etc/nginx/mime.types; '+redirect.split('256;')[-1]+' server { '+checkred+' listen 127.0.0.1:'+str(port)+'; root '+str(live/'public')+'; '+rule+' } }')
    check=subprocess.run(['/usr/sbin/nginx','-p',str(p)+'/', '-c',str(cfg),'-t'],capture_output=True,text=True)
    if check.returncode:raise ValueError('map_hash' if 'map_hash' in check.stderr else 'loopback')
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
            assert res.getheader('Content-Security-Policy')
        for url,dest in aliases.items():
            stage='alias '+url
            res,_=get(url+'?ref=live')
            assert res.status==301 and res.getheader('Location')=='https://xuanjunai.xin'+(dest.replace('#','?ref=live#') if '#' in dest else dest+'?ref=live')
        stage='method';x=get(next(iter(routes)),'POST')[0].status
        if x!=403:raise ValueError(str(x))
        stage='missing';x=get('/ar/not-listed')[0].status
        if x!=404:raise ValueError(str(x))
    finally:
        if proc.poll() is None:proc.terminate()
        proc.wait(timeout=45)
    assert conf.read_bytes()==original and (b/'current').resolve()==live
    (p/'ok').write_text(sha(candidate))
    stage='passed'
    note(status=[len(routes),len(aliases),sha(candidate)],public=len(dup))
except BaseException as e:
    import traceback
    note(status=[type(e).__name__,traceback.extract_tb(e.__traceback__)[-1].lineno,k if stage=='extract' and 'k' in locals() else '',sha(original) if 'original' in locals() else '',str(e)[:70] if isinstance(e,ValueError) else ''])
    raise SystemExit(40+traceback.extract_tb(e.__traceback__)[-1].lineno)
PY
