#!/usr/bin/bash
set -euo pipefail
work=$(mktemp -d /run/xj-f-overview-cutover.XXXXXX)
cat > "$work/driver.py" <<'PY'
import fcntl,hashlib,json,os,stat,subprocess,sys,tempfile,time
from contextlib import contextmanager
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import Request,urlopen
from urllib.error import HTTPError

ROOT=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
CONTROL=ROOT.parent/'workbench-auto-20261123.l5XPGaCJ/controller'
SOCKET=Path('/run/xuanjun-community-preview/preview.sock')
PINS=[["transaction","portal_release_transaction.py","6c0925ac250c380109f3aacb7449664aabb6c163","4a9c97bd1d1fe24d63d8c3d4c2a20298160ebb80629e74862b23b2a945b1650d"],["startup","portal_protected_startup_umask.py","9749531a6b4ea31a367f28092073fbc94d00b181","23cbf334aedef0f9736a439862a31d078ab0d7e4bf8d0b8ca54442332adbf386"],["portal","portal-f-overview-candidate.js","95c1fd21c4d0ea538afc8ebe792d19898fb7cd79","f16b644a22d9a0ccad4b465b91fd02dee254b45bf790ce62694b247a4c7b8495"],["bridge","f_mall_read_bridge_candidate.py","95c1fd21c4d0ea538afc8ebe792d19898fb7cd79","6e26a1f899e9bd9f1d76f750ff4a37d2869ba6f24c6d18b18fe1129a739d2787"],["upgrade","upgrade_platform_overview.py","95c1fd21c4d0ea538afc8ebe792d19898fb7cd79","1fefb2b413246b379db301dfe68a867bab019ef08c72272eef66b3b61c53dd61"],["payee","upgrade_payee_reads.py","265e3ead3f82474a0a35b25330aba17101902b04","33f483eed44ad86b1670963772043323d136f608f9c0a6ee1d883fc1b1255072"]]
SOURCE='https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/'
ASSET='https://uk.wenwenwenyiyiyi.work/community-preview/community/portal.js'
BASE='5d082d05405d50c1c07cc64519c4b9c455e37710ae6e58998ec77a5120467ba5'
SIGNATURES={
    'preflight.py':'17d8751cd340e63146fb10ff6bb724e60cd8c93d768ae25de822206e4152457b',
    'original_locks.py':'b8fd6e89de4d3d83905173a2bc36c0fa6846e1ef953dc4227f91e79e4dc9f6b6',
}
def digest(blob):
    return hashlib.sha256(blob).hexdigest()

def read_url(url):
    with urlopen(Request(url,headers={'Cache-Control':'no-cache'}),timeout=4) as response:
        data=response.read(65537)
    assert len(data)<=65536
    return data

def module(blob,name):
    space={}
    exec(compile(blob,name,'exec'),space)
    return space

def proc_option(process,flag):
    parts=(process/'cmdline').read_bytes().removesuffix(b'\0').split(b'\0')
    value=next((arg.split(b'=',1)[1] for arg in parts if arg.startswith(flag+b'=')),None)
    return value or parts[parts.index(flag)+1]


F_TARGET=Path('/home/admin/f-0130-test-slot/mall-preflight-NTuLpI/community_mall_settings_bridge.py')
F_RECEIPT=Path('/var/lib/xj-f-read-envelope-release')
F_UNIT='xuanjun-community-f-0130.service'
F_HEALTH='https://uk.wenwenwenyiyiyi.work/community-f-0130/community/health'

def f_pid():
    return int(subprocess.check_output(['/usr/bin/systemctl','show',F_UNIT,'-p','MainPID','--value'],timeout=5))

def f_environment(process):
    keys=(b'F_MALL_READ_REALMS=',b'F_MALL_REFUND_REALMS=',b'F_MALL_SETTINGS_CONFIG=')
    data=(Path('/proc')/str(process)/'environ').read_bytes().split(b'\0')
    return tuple(sorted(item for item in data if item.startswith(keys)))

def f_restart(after_pid, signature):
    subprocess.run(['/usr/bin/systemctl','restart',F_UNIT],check=True,timeout=24)
    process=f_pid()
    assert process>1 and process!=after_pid and f_environment(process)==signature
    for attempt in range(8):
        try:
            with urlopen(F_HEALTH,timeout=2) as response:
                if response.status==200:
                    return
        except OSError:
            time.sleep(.5)
    raise RuntimeError('F_OVERVIEW_RECEIVER_HEALTH_NOT_CONFIRMED')

@contextmanager
def f_change(upgrade, payee, candidate):
    assert F_RECEIPT.resolve()==F_RECEIPT and F_RECEIPT.stat().st_uid==0
    assert stat.S_IMODE(F_RECEIPT.stat().st_mode)==0o700
    with (F_RECEIPT/'release.lock').open('a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        manifest=F_RECEIPT/'manifest.json'
        proof=F_RECEIPT/'isolated-pass.json'
        assert all(p.resolve()==p and p.is_file() and p.stat().st_uid==0 for p in (manifest,proof))
        assert manifest.read_bytes()==proof.read_bytes()
        assert F_TARGET.resolve()==F_TARGET and F_TARGET.is_file() and F_TARGET.stat().st_nlink==1
        before=F_TARGET.read_bytes()
        assert digest(before)==json.loads(manifest.read_bytes())['after']
        overview=upgrade['upgrade_receiver'](before.decode(),candidate.decode())
        after=payee['upgrade'](overview).encode()
        assert after!=before
        info=F_TARGET.stat()
        backup=Path(tempfile.mkdtemp(prefix='overview-backup-',dir=F_RECEIPT))/F_TARGET.name
        with backup.open('xb') as stream:
            os.fchmod(stream.fileno(),0o600)
            stream.write(before)
            stream.flush()
            os.fsync(stream.fileno())
        assert backup.read_bytes()==before and F_TARGET.read_bytes()==before

        def replace(payload):
            fd,name=tempfile.mkstemp(prefix='.f-overview-',dir=F_TARGET.parent)
            try:
                with os.fdopen(fd,'wb') as stream:
                    os.fchown(stream.fileno(),info.st_uid,info.st_gid)
                    os.fchmod(stream.fileno(),stat.S_IMODE(info.st_mode))
                    stream.write(payload)
                    stream.flush()
                    os.fsync(stream.fileno())
                os.replace(name,F_TARGET)
            finally:
                Path(name).unlink(missing_ok=True)

        old=f_pid()
        assert old>1
        signature=f_environment(old)
        assert any(item.startswith(b'F_MALL_READ_REALMS=') for item in signature)
        try:
            replace(after)
            f_restart(old,signature)
            assert F_TARGET.read_bytes()==after
            yield
        except BaseException:
            if F_TARGET.read_bytes()==after:
                process=f_pid()
                replace(before)
                f_restart(process,signature)
            assert F_TARGET.read_bytes()==before
            raise

stage=1
startup=None
adapter={}
try:
    for filename,pin in SIGNATURES.items():
        path=CONTROL/filename
        assert path.resolve()==path and digest(path.read_bytes())==pin
    sys.path.insert(0,str(CONTROL))
    import preflight
    import original_locks
    assets={}
    for key,name,ref,pin in PINS:
        blob=read_url(SOURCE+ref+'/f-admin-ci/'+name)
        assert digest(blob)==pin
        assets[key]=blob
    transaction=module(assets['transaction'],'portal-release-transaction.py')
    adapter=module(assets['startup'],'portal-protected-startup.py')
    upgrade=module(assets['upgrade'],'portal-overview-upgrade.py')
    payee=module(assets['payee'],'portal-payee-read-upgrade.py')
    own=transaction['socket_owner']
    adapter['restore_original_lock_files'](original_locks)
    with original_locks.writer_locks():
        live=read_url(ASSET)
        assert digest(live)==BASE
        startup=adapter['Startup'](ROOT,SOCKET,own,preflight,recover_previous_cutover=True)
        process=Path('/proc')/str(startup.old)
        plan=json.loads(Path(os.fsdecode(proc_option(process,b'--plan'))).read_bytes())
        assert Path(plan['socket_path'])==SOCKET
        host=urlsplit(plan['https_origin']).netloc
        assert host=='uk.wenwenwenyiyiyi.work'
        def healthy():
            cmd=['/usr/bin/setpriv','--reuid',str(plan['nginx_uid']),'--regid',str(plan['nginx_gid']),
                 '--clear-groups','/usr/bin/curl','-fsS','--max-time','2','--unix-socket',str(SOCKET),'-H',
                 'Host: '+host,'-H','X-Xuanjun-Client-IP: 127.0.0.1','http://localhost/community/health']
            return subprocess.run(cmd,timeout=3,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0
        assert healthy() and startup.owner(SOCKET)==startup.old
        assert read_url(ASSET)==live
        js='demos/community-stage/communities.js'
        original_js=(ROOT/js).read_bytes()
        prefix=b'/community-preview/community/'
        raw=b'/community/'
        proposed=assets['portal']
        if original_js!=live:
            assert live.replace(prefix,raw)==original_js
            proposed=proposed.replace(prefix,raw)
        backend='scripts/community_admin_management.py'
        sender='scripts/community_mall_settings_bridge.py'
        overview_admin=upgrade['upgrade_portal_dispatch']((ROOT/backend).read_text())
        proposed_admin=payee['upgrade_dispatch'](overview_admin).encode()
        overview_sender=upgrade['upgrade_sender']((ROOT/sender).read_text())
        proposed_bridge=payee['upgrade_sender'](overview_sender).encode()
        compile(proposed_admin,backend,'exec')
        compile(proposed_bridge,sender,'exec')
        candidates={backend:proposed_admin,sender:proposed_bridge,js:proposed}
        manifest={key:{'before':digest((ROOT/key).read_bytes()),'candidate':value,'after':digest(value)}
                  for key,value in candidates.items()}
        vault=ROOT.parent/'f-admin-overview-rollbacks'
        vault.mkdir(mode=0o700,exist_ok=True)
        assert vault.resolve()==vault and vault.stat().st_uid==0 and vault.stat().st_mode&0o777==0o700
        release=transaction['Release'](ROOT,tuple(candidates),manifest,vault/('release-'+str(os.getpid())))
        def verify_old():
            startup.verify_old()
            assert healthy() and read_url(ASSET)==live
        def assert_denied():
            request=Request(ASSET.rsplit('/',1)[0]+'/admin',
                            data=b'{"operation":"mall_overview","params":{}}',
                            headers={'Content-Type':'application/json','Origin':'https://'+host})
            try:
                with urlopen(request,timeout=4):pass
            except HTTPError as error:
                if error.code in (401,403):return
                raise
            raise RuntimeError('ADMIN_AUTHORIZATION_REQUIRED')
        def verify_candidate():
            startup.verify_started(healthy)
            assert read_url(ASSET)==assets['portal']
            assert_denied()
        def verify_restored():
            if startup.child is not None:
                startup.verify_started(healthy)
            else:
                startup.verify_old()
                assert healthy()
            assert read_url(ASSET)==live
        with f_change(upgrade,payee,assets['bridge']):
            release.apply(verify_old,startup.signal_old,lambda:startup.wait_old(35),startup.start,
                          startup.stop_candidate,verify_candidate,verify_restored)
    stage=0
except Exception as fault:
    stage=adapter.get('failure_code',lambda e:100+e.__traceback__.tb_lineno)(fault)
finally:
    Path(__file__).with_name('receipt').write_text(str(stage))
    if startup is not None:startup.close()
PY
systemd-run -q --unit="xj-f-overview-cutover-${work##*.}" -p KillMode=process -p RemainAfterExit=yes /usr/bin/python3.11 -IB "$work/driver.py"
for i in {1..40}; do [[ -s "$work/receipt" ]] && break; sleep 1; done
[[ -s "$work/receipt" ]] || exit 1
read -r stage < "$work/receipt" || true
[[ $stage == 0 ]] || { printf 'F_ASSEMBLY_PHASE HANDOFF RuntimeError %s\n' "$stage"; exit 1; }
