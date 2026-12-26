#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import fcntl,hashlib,os,stat,re,tempfile,json,time,signal,subprocess,zipfile,shutil,sys,traceback
from pathlib import Path
def fail(t,e,tb):
    sys.exit(30+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=fail
pin='1c5f8d6c96367d22b11c52e608d3619889c9dddabd3c65568f979c8bfd1c4ed9'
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
def get(path):
    return subprocess.check_output(['/usr/bin/curl','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-fsS','--max-time','9','https://xuanjunai.xin'+path])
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
import concurrent.futures as cf
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+pin+'.zip')
assert src.resolve()==src and sha(src.read_bytes())==pin
z=zipfile.ZipFile(src)
m=json.loads(z.read('manifest.json'))
css='assets/market-saas-331cb361a7e4.js'
js='assets/market-saas-f145212d62a4.js'
assert len(m)==23 and set(z.namelist())=={css,'manifest.json',*(v[0] for v in m.values())}
old={u:r[2] for u,r in m.items()}
new={u:r[3] for u,r in m.items()}
new['/'+css]='331cb361a7e41413ac7cf15626c9b7ceb09de52700d7dbdce8823034fbeb6261'
def verify(table):
 def test(u):
    for i in range(8):
        try:
            if sha(get(u))==table[u]:return
        except subprocess.CalledProcessError:pass
        time.sleep(1)
    raise ValueError(u)
 with cf.ThreadPoolExecutor(5) as pool:list(pool.map(test,table))
def put(k,body):
 f=area/k
 assert f.resolve()==f
 f.parent.mkdir(parents=True,exist_ok=True)
 for par in f.parents:
    if par==area.parent:break
    assert par.stat().st_uid==0 and not par.stat().st_mode&0o022
    par.chmod(0o755)
 save(f,body,0o644)
if stage=='prepare':
 p.mkdir(exist_ok=True,mode=0o700)
 assert p.stat().st_uid==0 and not p.stat().st_mode&0o077
 before=conf.read_bytes()
 t=before.decode()
 assert 'location ^~ /customer/checkout/' in t and css not in t
 put(css,z.read(css))
 seen=set()
 def swap(match):
    u=match[1]
    line=match[0]
    if u not in m:return line
    root=str(b/'public-deltas'/('pr122-locale21-'+m[u][1]))
    if root+';' not in line:return line
    assert u not in seen and line.count(root)==1
    seen.add(u)
    return line.replace(root,str(area))
 t=re.sub(r'(?m)^[ \t]*(?:location\s+=\s+)?(/[\w./-]+|/)[ \t]+.*?public-deltas/.*$',swap,t)
 assert seen==set(m)
 for u,(k,owner,prev,h) in m.items():
    assert re.fullmatch('[a-z0-9./-]+',k) and '..' not in k and not k.startswith('/') and (k.endswith('.html') or k=='global-orbit/orbit-e799.js')
    assert re.fullmatch(r'/(?:[a-z-]+/)?marketplace/',u) and k==u[1:]+'index.html' and owner=='31efc22a3858' or (k=='global-orbit/orbit-e799.js' and u=='/'+k and owner=='31efc22a3858')
    f=b/'public-deltas'/('pr122-locale21-'+owner)/k
    assert f.resolve()==f and sha(f.read_bytes())==prev
    body=z.read(k)
    assert sha(body)==h
    put(k,body)
 marker='location = /assets/public-controls-075ec163f497.css {'
 assert t.count(marker)==1
 line='location = /'+css+' { limit_except GET { deny all; } include /etc/nginx/pr122-minimal-cutover/static-security.conf; root '+str(area)+'; try_files /'+css+' =404; }'
 after=t.replace(marker,line+'\n    '+marker).encode()
 save(p/'before',before,0o600)
 save(p/'after2',after,0o600)
 syntax(p/'before')
 syntax(p/'after2')
 verify(old)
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
for u,h in new.items():
 f=area/(css if u=='/'+css else m[u][0])
 assert f.resolve()==f and sha(f.read_bytes())==h
if stage=='rollback':
 before,after=after,before
 old,new=new,old
assert conf.read_bytes()==before
sentinel=['/customer/center/','/assets/market-saas-f145212d62a4.js','/global-orbit/','/assets/public-controls-075ec163f497.css']
preserve={u:sha(get(u)) for u in sentinel}
try:
 set_conf(before,after)
 subprocess.run(['/usr/sbin/nginx','-t'],check=True,capture_output=True)
 reload()
 verify(new)
 verify(preserve)
except Exception:
 if conf.read_bytes()==after:
    set_conf(after,before)
    reload()
 verify(old)
 raise
PY
