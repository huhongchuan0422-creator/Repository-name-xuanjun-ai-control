#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os, stat, grp, pwd, json, hashlib, fcntl, tempfile, subprocess, sys, time, traceback
def report(t,e,tb):sys.exit(20+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=report
root=P('/usr/local/lib/xuanjun-customer-center')
state=P('/var/lib/xj-cloud-release-intake/saas-office-code-ab7aea5a')
vhost=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
unit='xuanjun-customer-center.service'
drop=P('/etc/systemd/system')/(unit+'.d')/'75-saas-office-speech.conf'
data=P('/var/lib/xuanjun-saas-office')
sock=P('/run/xuanjun-customer-api/office.sock')
lock=P('/var/lib/xuanjun-pr122-site-hub/transaction.lock').open('rb')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
def digest(b):return hashlib.sha256(b).hexdigest()
def checked(p):
    assert p.resolve()==p and p.is_file()
    return p.read_bytes()
def put(p,b):
    assert p.resolve()==p and p.parent.is_dir()
    if b is None:
        p.unlink(missing_ok=True)
        return
    st=p.stat() if p.exists() else None
    with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
        if st:os.fchown(f.fileno(),st.st_uid,st.st_gid)
        os.fchmod(f.fileno(),stat.S_IMODE(st.st_mode) if st else 0o644)
        f.write(b)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name,p)
def run(*args):
    result=subprocess.run(args,capture_output=True,timeout=25)
    if result.returncode:raise RuntimeError(args[0])
    return result.stdout
def site(path,post=False):
    args=['/usr/bin/curl','-sS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1']
    if post:args += ['-X','POST','-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','-H','Sec-Fetch-Site: same-origin','-H','X-XJ-Revision: 1','-H','X-CSRF-Token: probe','-H','X-Desktop-Account: probe','-H','X-XJ-Project: probe','--data','{}','-o','/dev/null','-w','%{http_code}']
    return run(*args,'https://xuanjunai.xin'+path)
old={}
new={}
proof=json.loads(checked(state/'digests.json'))
assert set(proof['before']) <= set(proof['after']) and len(proof['after'])==6
for key,sha in proof['after'].items():
    p=root/key
    new[p]=checked(state/'after'/key)
    assert digest(new[p])==sha
    if key in proof['before']:
        old[p]=checked(state/'before'/key)
        assert digest(old[p])==proof['before'][key]
    else:old[p]=None
route=state/'runtime-plan'
route_proof=json.loads(checked(route/'sha.json'))
for key,target in [('nginx-after',vhost),('service-after',drop)]:
    new[target]=checked(route/key)
    assert digest(new[target])==route_proof[key]
old[vhost]=checked(route/'nginx-before')
assert digest(old[vhost])==route_proof['nginx-before']
old[drop]=None
assert all((not p.exists() and not p.is_symlink()) if b is None else checked(p)==b for p,b in old.items())
assert not sock.exists() and not sock.is_symlink()
run('/usr/sbin/nginx','-t')
run('/usr/bin/systemctl','is-active','--quiet',unit)
market='/api/public/saas/catalog/v1'
price=json.loads(site(market))
assert not any(x['checkoutEnabled'] for x in price['items'])
owner=pwd.getpwnam('xuanjun-customer')
if not data.exists():
    data.mkdir(mode=0o700)
    os.chown(data,owner.pw_uid,owner.pw_gid)
assert data.resolve()==data and data.stat().st_uid==owner.pw_uid and not data.stat().st_mode&0o077
touched=[]
try:
    for target,b in new.items():
        if target==vhost:continue
        put(target,b)
        touched.append(target)
    run('/usr/bin/systemctl','daemon-reload')
    run('/usr/bin/systemctl','restart',unit)
    for _ in range(30):
        if sock.is_socket():break
        time.sleep(.2)
    assert sock.is_socket() and sock.stat().st_gid==grp.getgrnam('nginx').gr_gid
    run('/usr/bin/systemctl','is-active','--quiet',unit)
    put(vhost,new[vhost]); touched.append(vhost)
    run('/usr/sbin/nginx','-t')
    run('/usr/bin/systemctl','reload','nginx')
    direct=run('/usr/bin/curl','-sS','--max-time','6','--unix-socket',str(sock),'-X','POST','-H','Origin: https://xuanjunai.xin','-H','Sec-Fetch-Site: same-origin','-H','Content-Type: application/json','-H','X-XJ-Revision: 1','-H','X-CSRF-Token: probe','-H','X-Desktop-Account: probe','-H','X-XJ-Project: probe','--data','{}','-o','/dev/null','-w','%{http_code}','http://localhost/customer/center/api/office-speech/latest')
    if direct not in (b'401',b'403'):raise SystemExit({b'400':163,b'404':164,b'500':166,b'503':168}.get(direct,169))
    for _ in range(15):
        code=site('/customer/center/api/office-speech/latest',True)
        if code in (b'401',b'403'):break
        time.sleep(.3)
    if code not in (b'401',b'403'):raise SystemExit({b'200':150,b'301':151,b'302':152,b'400':153,b'404':154,b'421':155,b'500':156,b'502':157,b'503':158,b'504':159}.get(code,160))
    assert site('/customer/center/api/office-speech/unknown',True)==b'404'
    assert json.loads(site(market))==price
    assert all(checked(p)==b for p,b in new.items())
except BaseException:
    for p in reversed(touched):
        assert checked(p)==new[p]
        put(p,old[p])
    run('/usr/bin/systemctl','daemon-reload')
    run('/usr/bin/systemctl','restart',unit)
    run('/usr/sbin/nginx','-t')
    run('/usr/bin/systemctl','reload','nginx')
    raise
PY
