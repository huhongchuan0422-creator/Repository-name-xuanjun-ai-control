#!/usr/bin/bash
set -euo pipefail
work=$(mktemp -d /run/xj-f-session-lifetime.XXXXXX)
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
PINS=[["transaction","portal_release_transaction.py","6c0925ac250c380109f3aacb7449664aabb6c163","4a9c97bd1d1fe24d63d8c3d4c2a20298160ebb80629e74862b23b2a945b1650d"],["startup","portal_protected_startup_umask.py","9749531a6b4ea31a367f28092073fbc94d00b181","23cbf334aedef0f9736a439862a31d078ab0d7e4bf8d0b8ca54442332adbf386"],["session","upgrade_portal_admin_session_lifetime.py","e42b3b782f843bace141557b747d51dd868bfff9","5c2b21b06302d555c3f76d84e855067a990905e16e11d07711a082590f2c4fd1"]]
SOURCE='https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/'
ASSET='https://uk.wenwenwenyiyiyi.work/community-preview/community/portal.js'
BASE='799b0619320e5d6c6ee0216ab76fc35ded649da3204c46b08a682e1d3d0b0268'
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
    session=module(assets['session'],'portal-admin-session-upgrade.py')
    own=transaction['socket_owner']
    adapter['restore_original_lock_files'](original_locks)
    with original_locks.writer_locks():
        live=read_url(ASSET)
        assert digest(live)==BASE
        startup=adapter['Startup'](ROOT,SOCKET,own,preflight)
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
        module_path='scripts/community_web_session.py'
        original=(ROOT/module_path).read_bytes()
        proposed=session['upgrade'](original.decode()).encode()
        compile(proposed,module_path,'exec')
        candidates={module_path:proposed}
        manifest={key:{'before':digest((ROOT/key).read_bytes()),'candidate':value,'after':digest(value)}
                  for key,value in candidates.items()}
        vault=ROOT.parent/'f-admin-session-lifetime-rollbacks'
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
            assert read_url(ASSET)==live and (ROOT/module_path).read_bytes()==proposed
            assert_denied()
        def verify_restored():
            if startup.child is not None:
                startup.verify_started(healthy)
            else:
                startup.verify_old()
                assert healthy()
            assert read_url(ASSET)==live
        release.apply(verify_old,startup.signal_old,lambda:startup.wait_old(35),startup.start,
                      startup.stop_candidate,verify_candidate,verify_restored)
    stage=0
except Exception as fault:
    stage=adapter.get('failure_code',lambda e:100+e.__traceback__.tb_lineno)(fault)
finally:
    Path(__file__).with_name('receipt').write_text(str(stage))
    if startup is not None:startup.close()
PY
systemd-run -q --unit="xj-f-session-lifetime-${work##*.}" -p KillMode=process -p RemainAfterExit=yes /usr/bin/python3.11 -IB "$work/driver.py"
for i in {1..40}; do [[ -s "$work/receipt" ]] && break; sleep 1; done
[[ -s "$work/receipt" ]] || exit 1
read -r stage < "$work/receipt" || true
[[ $stage == 0 ]] || { printf 'F_ASSEMBLY_PHASE HANDOFF RuntimeError %s\n' "$stage"; exit 1; }
