#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,os,stat,re,tempfile,json,time,signal,subprocess,zipfile,shutil,sys,traceback
from pathlib import Path
def fail(t,e,tb):
    sys.exit(190+list(files).index(str(e)) if str(e) in files else 30+traceback.extract_tb(tb)[-1].lineno)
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
        for attempt in range(24):
            try:
                actual=sha(get(url(name)))
            except subprocess.CalledProcessError as failure:
                actual='curl-'+str(failure.returncode)
            if actual==digest:break
            time.sleep(1)
        else:
            (p/'verify-failure.json').write_text(json.dumps([name,digest,actual]))
            raise ValueError(name)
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
