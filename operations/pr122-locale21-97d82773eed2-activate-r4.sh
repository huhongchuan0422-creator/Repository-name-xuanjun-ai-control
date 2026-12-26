#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,os,stat,re,tempfile,json,time,signal,subprocess,zipfile,shutil,sys,traceback
from pathlib import Path
def fail(t,e,tb):
    sys.exit(30+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=fail
pin='97d82773eed225a506e4d928aba915f5b4f6f53ecfd1819875d496a331723794'
stage='activate'
files={'index.html': '42bca4cd793a7647112612b005ba306f369a019f70e93ef26e8ffdcddbfdeecd', 'orbit-e799.js': '0b0f43d49cf164b5afe5056337d62870dadfd88209d326ee8b6a5cd2ec98811a', 'orbit-e799.css': '1e09bed2b7cd0b97838f427ecbd08ca45096b64968bc1a2dbcb5322ead88bc1a', 'boundaries.js': '94e2d69bec6e34b0e867ef11fe8ff93e68a11210c095356329427c7d315d67d4', 'earth-daymap-data.js': '356ac4f6028ddfe0e8f4a28a5043a8271fc8b9b757d2cdb2492debe8fecff3ac', 'earth-daymap-attribution.txt': '119f2e5f41f1ac4924544b09ccc97340ab389fdc8c73e7edc6174990da2f0e0f', 'world-atlas-LICENSE.txt': '8048290dfdb6e83fbed17e8985c8cfc4ce9da9b842642f3d3e497280790cfa31'}
old={'index.html': 'e0ea8925011124b9992a92363a4d46a0e0cf34180fdf19adcb9eaa258918202e', 'orbit-e799.js': '96628db35829a5ab70febe2746cada22ed1a702ed754359f4a79a9a9ceaeaf7f', 'orbit-e799.css': 'aa03fe80cede8123cbfc77abb26cd5d01b1f78ce37edbdc0c235f1ba1d9f8a8c'}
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
def url(name):return '/global-orbit/'+('' if name=='index.html' else name)
def get(path):
    return subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','9','https://xuanjunai.xin'+path])
def verify(table):
    for name,digest in table.items():
        for attempt in range(5):
            if sha(get(url(name)))==digest:break
            time.sleep(.5)
        else:raise ValueError(name)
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
    verify(old)
    p.mkdir(exist_ok=True,mode=0o700)
    assert p.stat().st_uid==0 and not p.stat().st_mode&0o077
    src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
    assert src.resolve()==src and sha(src.read_bytes())==pin
    for directory in [area,area/'global-orbit']:
        assert directory.resolve()==directory
        if not directory.exists():
            directory.mkdir();directory.chmod(0o755)
        assert directory.stat().st_uid==0 and not directory.stat().st_mode&0o022
    with zipfile.ZipFile(src) as z:
        assert sorted(z.namelist())==sorted(files)
        for name,digest in files.items():
            body=z.read(name)
            assert sha(body)==digest
            save(area/'global-orbit'/name,body,0o644)
    before=conf.read_bytes()
    text=before.decode()
    extra=[]
    for name in files:
        pattern=r'location\s+=\s+'+re.escape(url(name))+r'\s*\{(?:[^{}]|\{[^{}]*\})*\}'
        matches=re.findall(pattern,text)
        line='location = '+url(name)+' { limit_except GET { deny all; } root '+str(area)+'; try_files /global-orbit/'+name+' =404; }'
        if name in old:
            assert len(matches)==1 and 'limit_except GET' in matches[0]
            assert 'try_files /global-orbit/'+name+' =404;' in matches[0]
            current=matches[0]
            if 'root ' in current:
                assert name.endswith('.css') and '/public-deltas/pr122-orbit-fit-aa03fe80cede;' in current
                target=current.replace('pr122-orbit-fit-aa03fe80cede',job)
            else:
                target=current.replace('try_files','root '+str(area)+'; try_files')
            text=text.replace(current,target,1)
        else:
            assert not matches
            extra.append(line)
    marker='location = /global-orbit/ {'
    assert text.count(marker)==1
    after=text.replace(marker,'\n    '.join(extra)+'\n    '+marker).encode()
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
    assert sha((area/'global-orbit'/name).read_bytes())==h
if stage=='rollback':
    before,after=after,before
    old,files=files,old
assert conf.read_bytes()==before
verify(old)
preserve={u:sha(get(u)) for u in ['/','/downloads/','/customer/center/']}
try:
    set_conf(before,after)
    subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
    reload()
    verify(files)
    assert all(sha(get(u))==h for u,h in preserve.items())
except Exception:
    if conf.read_bytes()==after:
        set_conf(after,before)
        reload()
    verify(old)
    raise
PY
