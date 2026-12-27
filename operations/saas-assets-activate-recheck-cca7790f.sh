#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import os, stat, grp, pwd, json, hashlib, fcntl, tempfile, subprocess, sys, time, traceback
def report(t,e,tb):sys.exit(20+traceback.extract_tb(tb)[-1].lineno)
sys.excepthook=report
root=P('/usr/local/lib/xuanjun-customer-center')
state=P('/var/lib/xj-cloud-release-intake/saas-assets-cca7790f')
vhost=P('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
unit='xuanjun-customer-center.service'
data=P('/var/lib/xuanjun-saas-assets')
drop=P('/etc/systemd/system/xuanjun-customer-center.service.d/77-saas-asset-library.conf')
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
    for _ in range(3 if args[0].endswith('/curl') else 1):
        result=subprocess.run(args,capture_output=True,timeout=25)
        if result.returncode==0:return result.stdout
        time.sleep(.3)
    if args[0].endswith('/nginx'):
        if b'duplicate location' in result.stderr:raise SystemExit(141)
        if b'unknown directive' in result.stderr:raise SystemExit(142)
        raise SystemExit(143)
    if args[0].endswith('/systemctl'):
        raise SystemExit({'restart':144,'reload':145,'daemon-reload':146,'is-active':147}.get(args[1],148))
    if args[0].endswith('/curl'):raise SystemExit(160+min(35,result.returncode))
    raise SystemExit(199)
def site(path,post=False):
    args=['/usr/bin/curl','-sS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1']
    if post:args += ['-X','POST','-H','Origin: https://xuanjunai.xin','-H','Content-Type: application/json','-H','Sec-Fetch-Site: same-origin','-H','X-XJ-Revision: 1','-H','X-CSRF-Token: probe','-H','X-Desktop-Account: probe','-H','X-XJ-Project: probe','--data','{}','-o','/dev/null','-w','%{http_code}']
    return run(*args,'https://xuanjunai.xin'+path)
old={}
new={}
proof=json.loads(checked(state/'digests.json'))
expected={root/name for name in ('scripts/saas_bundle_access.py','scripts/office_listener.py',
    'scripts/pr122_customer_http.py','deploy/pr122-customer-center/ui/app.js','scripts/asset_library_center.py','scripts/asset_library_store.py',
    'CUSTOMER_MANIFEST.json')}|{vhost,drop}
assert {P(name) for name in proof['after']}==expected
assert {P(name) for name in proof['before']}==expected-({drop}|{root/('scripts/'+k) for k in ('asset_library_center.py','asset_library_store.py')})
for name,d in proof['after'].items():
    p=P(name)
    new[p]=checked(state/'after'/name.lstrip('/'))
    assert digest(new[p])==d
    if name in proof['before']:
        old[p]=checked(state/'before'/name.lstrip('/'))
        assert digest(old[p])==proof['before'][name]
    else:old[p]=None
assert all((not p.exists() and not p.is_symlink()) if raw is None else checked(p)==raw for p,raw in old.items())
assert sock.is_socket()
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
    for _ in range(20):
        ocr=run('/usr/bin/curl','-sS','--max-time','6','--resolve','xuanjunai.xin:443:127.0.0.1','-X','POST','-H','Origin: https://xuanjunai.xin','-H','Sec-Fetch-Site: same-origin','-H','Content-Type: image/png','-H','X-XJ-Revision: 1','-H','X-CSRF-Token: probe','-H','X-Desktop-Account: probe','-H','X-XJ-Project: probe','--data','qa','-o','/dev/null','-w','%{http_code}','https://xuanjunai.xin/customer/center/api/document-ocr/extract')
        if ocr in (b'401',b'403'):break
        time.sleep(.25)
    if ocr not in (b'401',b'403'):raise SystemExit({b'200':171,b'400':172,b'404':174,b'415':175,b'500':176,b'502':177,b'503':178}.get(ocr,179))
    for index,op in enumerate(('draft','submit')):
        typ='audio/wav' if op=='draft' else 'application/json'
        body='RIFF'+('0'*40) if op=='draft' else '{}'
        for _ in range(20):
            code=run('/usr/bin/curl','-sS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','-X','POST','-H','Origin: https://xuanjunai.xin','-H','Sec-Fetch-Site: same-origin','-H','Content-Type: '+typ,'-H','X-XJ-Revision: 1','-H','X-CSRF-Token: probe','-H','X-Desktop-Account: probe','-H','X-XJ-Project: probe','--data',body,'-o','/dev/null','-w','%{http_code}','https://xuanjunai.xin/customer/center/api/voice-orders/'+op)
            if code in (b'401',b'403'):break
            time.sleep(.3)
        if code not in (b'401',b'403'):raise SystemExit(180+index*10+{b'200':1,b'400':2,b'404':4,b'502':7,b'503':8}.get(code,9))
    start=run('/usr/bin/curl','-sS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','-o','/dev/null','-w','%{http_code} %{redirect_url}','https://xuanjunai.xin/customer/checkout/start/voice-orders/')
    assert start==b'303 https://xuanjunai.xin/customer/center/#saas-buy=voice-orders'
    for _ in range(20):
        status=site('/customer/center/api/asset-library/search',True)
        if status in (b'401',b'403'):break
        time.sleep(.3)
    if status not in (b'401',b'403'):raise SystemExit({b'404':204,b'502':207,b'503':208}.get(status,209))
    start=run('/usr/bin/curl','-sS','--max-time','8','--resolve','xuanjunai.xin:443:127.0.0.1','-o','/dev/null','-w','%{http_code} %{redirect_url}','https://xuanjunai.xin/customer/checkout/start/asset-library/')
    assert start==b'303 https://xuanjunai.xin/customer/center/#saas-buy=asset-library'
    assert digest(site('/customer/center/app.js'))==digest(new[root/'deploy/pr122-customer-center/ui/app.js'])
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
