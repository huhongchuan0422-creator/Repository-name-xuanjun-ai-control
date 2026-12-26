#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,os,stat,re,tempfile,json,time,signal,subprocess,zipfile,shutil,sys,traceback
from pathlib import Path
def fail(t,e,tb):
    sys.exit(30+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=fail
pin='97fd0c1fa1c645a067f8c29d05924198291be6cff698e36dadb14455fc4f24f4'
stage='activate'

sha=lambda b:hashlib.sha256(b).hexdigest()
job='pr122-locale21-'+pin[:12]
b=Path('/var/www/wenwenwenyiyiyi.work')
live=b/'releases/pr122-orbit21-e0ea8925-r2'
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
p=Path('/var/lib/xj-cloud-release-intake')/job
area=b/'public-deltas'/job
lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
assert (b/'current').resolve()==live and p.resolve()==p and area.resolve()==area
assert conf.resolve()==conf and conf.is_file() and shutil.disk_usage(b).free>128*1024**2
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and sha(src.read_bytes())==pin
z=zipfile.ZipFile(src)
rows=json.loads(z.read('manifest.json'))
assert len(rows)==94 and sorted(z.namelist())==sorted(['manifest.json']+[v[0] for v in rows.values()])
files={k:v[3] for k,v in rows.items()}
old={k:v[2] for k,v in rows.items()}
def url(u):return u
def get(path):
    return subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','9','https://xuanjunai.xin'+path])
def verify(table):
    for name,digest in table.items():
        for attempt in range(12):
            try:
                actual=sha(get(url(name)))
            except subprocess.CalledProcessError as failure:
                actual='curl-'+str(failure.returncode)
            if actual==digest:break
            time.sleep(1)
        else:
            (p/'verify-failure.json').write_text(json.dumps([name,digest,actual]))
            raise ValueError(name)
def save(f,body,mode):
    assert f.resolve()==f
    if not f.exists():
        with f.open('xb') as w:
            w.write(body);w.flush();os.fsync(w.fileno())
        f.chmod(mode)
    t=f.stat()
    assert t.st_uid==0 and not t.st_mode&0o022 and f.read_bytes()==body
def syntax(candidate):
    main=Path('/etc/nginx/nginx.conf').read_text()
    pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
    assert len(re.findall(pattern,main))==1
    inc='\n'.join('include '+str(candidate if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
    (p/'test.conf').write_text(re.sub(pattern,lambda _:inc,main))
    subprocess.run(['/usr/sbin/nginx','-t','-c',str(p/'test.conf')],check=True,capture_output=True)
if stage=='prepare':
    p.mkdir(exist_ok=True,mode=0o700)
    assert p.stat().st_uid==0 and not p.stat().st_mode&0o077
    text=(before:=conf.read_bytes()).decode()
    assert 'location ^~ /customer/checkout/' in text
    for u,(file,source,prev,h) in rows.items():
        assert u=='/global-orbit/orbit-e799.js' and file==u[1:] or re.fullmatch(r'/(?:[a-z-]+/)?(?:custom-ai/(?:solution-fees|development-acceptance)|customer/projects|marketplace|search|capabilities/(?:ai-agents|local-tools)|delivery|guides/faq|task-center)?/?',u) and file in (u.lstrip('/')+'index.html',u.strip('/')+'/index.html',u.strip('/')+'.html')
        assert source in ('31efc22a3858','55804062d8f5','1c5f8d6c9636')
        assert re.fullmatch('[a-z0-9./-]+',file) and not file.startswith('/') and '..' not in file
        origin=b/'public-deltas'/('pr122-locale21-'+source)
        assert (origin/file).resolve()==origin/file and sha((origin/file).read_bytes())==prev
        out=area/file
        assert out.resolve()==out
        out.parent.mkdir(mode=0o755,parents=True,exist_ok=True)
        for parent in out.parents:
            if parent==area.parent:break
            assert parent.stat().st_uid==0 and not parent.stat().st_mode&0o022
            parent.chmod(0o755)
        body=z.read(file)
        assert sha(body)==h
        save(out,body,0o644)
        rule=r'(?m)^[ \t]*(?:location\s+=\s+)?'+re.escape(u)+r'[ \t]+.*?'+re.escape(str(origin))+r';.*$'
        lines=re.findall(rule,text)
        assert len(lines)==1
        line=lines[0]
        if 'location' in line:
            assert 'limit_except GET' in line and 'try_files /'+file+' =404;' in line
        assert line.count(str(origin))==1
        text=text.replace(line,line.replace(str(origin),str(area)),1)
    gate='    if ($xj_merged) { return 301 $xj_merged; }'
    assert text.count(gate)==1 and 'location = /favicon.ico' in text
    rules=''
    for src,lang in [('(?:zh-cn/)?','zh-cn'),('en/','en')]:
        rules+='    if ($uri ~ "^/'+src+'customer/projects/acceptance(?:/index[.]html|/)?$") { return 301 https://xuanjunai.xin/'+lang+'/custom-ai/development-acceptance$is_args$args; }\n'
    text=text.replace(gate,rules+gate)
    after=text.encode()
    assert len([1 for a,d in zip(before.splitlines(),text.replace(rules,"").encode().splitlines()) if a!=d])==len(rows)
    verify(old)
    save(p/'before',before,0o600)
    save(p/'after2',after,0o600)
    syntax(p/'before')
    syntax(p/'after2')
    assert conf.read_bytes()==before
    save(p/'ok',sha(after).encode(),0o600)
    sys.exit(0)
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


before=(p/'before').read_bytes()
after=(p/'after2').read_bytes()
assert sha(after)==(p/'ok').read_text()
for name,h in files.items():
    assert sha((area/rows[name][0]).read_bytes())==h
if stage=='rollback':
    before,after=after,before
    old,files=files,old
assert conf.read_bytes()==before
verify(old)
preserve={u:sha(get(u)) for u in ['/favicon.ico','/downloads/','/customer/center/','/zh-cn/guides/faq']}
try:
    set_conf(before,after)
    subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
    reload()
    verify(files)
    if stage=='activate':
        for code in ('','zh-cn/','en/'):
            for suffix in ('','/','/index.html'):
                origin='https://xuanjunai.xin/'
                base=origin+code+'customer/projects/acceptance'+suffix+'?v=1'
                res=subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','--max-time','7','-o','/dev/null','-w','%{http_code} %{redirect_url}',base])
                assert res.decode()=='301 '+origin+(code or 'zh-cn/')+'custom-ai/development-acceptance?v=1'
    assert all(sha(get(u))==h for u,h in preserve.items())
except Exception:
    if conf.read_bytes()==after:
        set_conf(after,before)
        reload()
    verify(old)
    raise
PY
