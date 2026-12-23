#!/usr/bin/bash
set -euo pipefail
work=$(mktemp -d /run/xj-f-community-management.XXXXXX)
cat > "$work/driver.py" <<'PY'
import fcntl,hashlib,json,os,re,stat,subprocess,sys,tempfile,time,ast
from contextlib import contextmanager
from pathlib import Path
from urllib.parse import urlsplit
from urllib.request import Request,urlopen
from urllib.error import HTTPError

ROOT=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
CONTROL=ROOT.parent/'workbench-auto-20261123.l5XPGaCJ/controller'
SOCKET=Path('/run/xuanjun-community-preview/preview.sock')
PINS=[["transaction","portal_release_transaction.py","6c0925ac250c380109f3aacb7449664aabb6c163","4a9c97bd1d1fe24d63d8c3d4c2a20298160ebb80629e74862b23b2a945b1650d"],["startup","portal_protected_startup_umask.py","9749531a6b4ea31a367f28092073fbc94d00b181","23cbf334aedef0f9736a439862a31d078ab0d7e4bf8d0b8ca54442332adbf386"]]
SOURCE='https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/'
ASSET='https://uk.wenwenwenyiyiyi.work/community-preview/community/portal.js'
BASE='5b44d9f73b6310bb04b44685797909fa37df2b9025606980a6be325a89bde135'
SIGNATURES={
    'preflight.py':'17d8751cd340e63146fb10ff6bb724e60cd8c93d768ae25de822206e4152457b',
    'original_locks.py':'b8fd6e89de4d3d83905173a2bc36c0fa6846e1ef953dc4227f91e79e4dc9f6b6',
}
def digest(blob):
    return hashlib.sha256(blob).hexdigest()

def read_url(url):
    with urlopen(Request(url,headers={'Cache-Control':'no-cache'}),timeout=4) as response:
        data=response.read(524289)
    assert len(data)<=524288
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
        stage=501
        patch=read_url(SOURCE+'254fb7e7f18b9a2b02b1047fdb0d56c287399712/f-admin-ci/connect_mall_refund_review.py')
        assert digest(patch)=='9a36356d8eebdd499e84a9a218ba72c96585389f5010e011d9c600ef514eca32'
        patcher=module(patch,'approved-refund-read-patch.py')
        native=Path('/home/admin/f-0130-test-slot/mall-preflight-NTuLpI/community_mall_settings_bridge.py')
        native_unit='xuanjun-community-f-0130.service'
        assert native.resolve()==native and native.is_file()
        native_meta=native.stat()
        assert native_meta.st_nlink==1
        native_before=native.read_bytes()
        native_after=patcher['update_bridge'](native_before.decode(),True).encode()
        compile(native_after,str(native),'exec')
        edit_bytes=read_url(SOURCE+'254fb7e7f18b9a2b02b1047fdb0d56c287399712/f-admin-ci/refund_review_page_edit.json')
        assert digest(edit_bytes)=='d4a7d9c1f4f1b9e6c5e10fa211c78c5359623bcb6681adee59b41692741d2af5'
        ui=json.loads(edit_bytes)
        ui_path='demos/community-stage/admin-shell.js'
        shell=ROOT/ui_path
        before_ui=shell.read_bytes()
        ui_url=ASSET.rsplit('/',1)[0]+'/admin-shell.js'
        public_ui=read_url(ui_url)
        assert shell.resolve()==shell and shell.stat().st_nlink==1
        assert before_ui.replace(b'\r\n',b'\n')==public_ui.replace(b'\r\n',b'\n') and digest(public_ui)==ui['before']
        updated=public_ui.decode().replace('\r\n','\n')
        for before,after in ui['edits']:
            assert updated.count(before)==1
            updated=updated.replace(before,after,1)
        after_ui=updated.encode()
        assert digest(after_ui)==ui['after']
        manifest={ui_path:{'before':digest(before_ui),'after':digest(after_ui),'candidate':after_ui}}
        for key,transform in (
                ('scripts/community_mall_settings_bridge.py',lambda source:patcher['update_bridge'](source,False)),
                ('scripts/community_admin_management.py',patcher['update_portal_dispatch'])):
            path=ROOT/key
            assert path.resolve()==path and path.stat().st_nlink==1
            before=path.read_bytes()
            after=transform(before.decode()).encode()
            compile(after,key,'exec')
            assert before!=after
            manifest[key]={'before':digest(before),'after':digest(after),'candidate':after}

        def native_pid():
            return int(subprocess.check_output(['/usr/bin/systemctl','show','-p','MainPID','--value',native_unit],timeout=6))
        def native_signature(pid):
            env=(Path('/proc')/str(pid)/'environ').read_bytes().split(b'\0')
            names=(b'F_MALL_SETTINGS_CONFIG=',b'F_MALL_READ_REALMS=',b'F_MALL_REFUND_REALMS=')
            return tuple(sorted(v for v in env if v.startswith(names)))
        signature=native_signature(native_pid())
        assert any(v.startswith(b'F_MALL_SETTINGS_CONFIG=') for v in signature)
        bridge_cfg=json.loads(Path(next(v.split(b'=',1)[1].decode() for v in signature if v.startswith(b'F_MALL_SETTINGS_CONFIG='))).read_bytes())
        assert bridge_cfg['portal_uid']==startup.uid and bridge_cfg['portal_gid']==startup.gid
        allowed=[uid for uid,owner in bridge_cfg['owners'].items() if owner=='system_community_platform']
        actor,=allowed
        def native_health():
            for attempt in range(10):
                try:
                    with urlopen('https://'+host+'/community-f-0130/community/health',timeout=2) as response:
                        if response.status==200:return True
                except OSError:time.sleep(.4)
            return False
        def put_native(data):
            fd,name=tempfile.mkstemp(dir=native.parent,prefix='.f-refund-read-')
            try:
                with os.fdopen(fd,'wb') as out:
                    os.fchown(out.fileno(),native_meta.st_uid,native_meta.st_gid)
                    os.fchmod(out.fileno(),stat.S_IMODE(native_meta.st_mode))
                    out.write(data);out.flush();os.fsync(out.fileno())
                os.replace(name,native)
            finally:Path(name).unlink(missing_ok=True)
        def restart_native():
            subprocess.run(['/usr/bin/systemctl','restart',native_unit],check=True,timeout=25,capture_output=True)
            assert native_health() and native_signature(native_pid())==signature
        keys=os.fsdecode(proc_option(process,b'--center-keys'))
        plan_path=os.fsdecode(proc_option(process,b'--plan'))
        proof=r"""
import base64,json,sqlite3,sys,time
from pathlib import Path
root,plan_path,keys,actor,socket_path=sys.argv[1:]
sys.path.insert(0,root)
from scripts.community_mini_host_config import load_protected
from scripts.pr122_customer_core import Center
from scripts.community_admin_authority import CHANNEL,CommunityAdminAuthority
from scripts.community_mall_settings_bridge import send_mall_settings
plan=load_protected(plan_path)
config=plan['community_admin_authority']
center=object.__new__(Center)
center.keys={k:base64.b64decode(v,validate=True) for k,v in load_protected(keys)['keys'].items()}
center.clock=time.time
center.activity_ready=False
uri=(Path(plan['center_root'])/'center.sqlite').resolve().as_uri()+'?mode=ro'
with sqlite3.connect(uri,uri=True) as db:
    db.row_factory=sqlite3.Row
    center.db=db
    center.index_key=db.execute("SELECT v FROM settings WHERE k='index_key'").fetchone()[0]
    row=db.execute('SELECT payload,active FROM links WHERE channel=? AND project=? AND subject_idx=?',(CHANNEL,config['project'],actor)).fetchone()
    assert row is not None and row['active']==1
    raw=json.loads(center.decrypt(row['payload'],f"{CHANNEL}:{actor}:{config['project']}"))
    authority=CommunityAdminAuthority(center,config['project'],config['tenant'],tuple(config['capabilities']),
                                      tuple(config['workspace_scopes']),raw['scope_binding_sha'])
    assert authority.manifest_sha==config['manifest_sha']
    verified=authority.authority(actor)
    assert verified['kind']=='ROOT'
    try:
        result=send_mall_settings(socket_path,verified,'mall_refunds',{'after_id':''},scene='f-love-mall')
    except PermissionError:
        raise SystemExit(21) from None
    except RuntimeError:
        raise SystemExit(22) from None
    if not isinstance(result.get('records'),list) or len(result['records'])<2:
        raise SystemExit(23)
    if not all(set(row)=={'application_id','reference','status','amount_minor','revision','return_required','return_review_available','review_allowed'} for row in result['records']):
        raise SystemExit(24)
    if not any(row['review_allowed'] is True and row['status']=='SUBMITTED' for row in result['records']):
        raise SystemExit(25)
    print('F_PORTAL_CONTROLLER_HELPER live_refund_review_readback_rows_'+str(len(result['records'])),flush=True)
"""
        def prove_refunds():
            global stage
            cmd=['/usr/bin/setpriv','--reuid',str(startup.uid),'--regid',str(startup.gid),
                 '--clear-groups',os.fsdecode(startup.argv[0]),'-IB','-c',proof,str(ROOT),plan_path,keys,actor,bridge_cfg['socket']]
            result=subprocess.run(cmd,cwd=ROOT,env=startup.environment,capture_output=True,text=True,timeout=14)
            if result.returncode:
                stage=600+abs(result.returncode)
                raise RuntimeError("REFUND_REVIEW_READBACK_FAILED")
            for row in result.stdout.splitlines():
                if re.fullmatch(r'F_PORTAL_CONTROLLER_HELPER live_refund_review_readback_rows_[0-9]+',row):print(row,flush=True)

        vault=ROOT.parent/'f-admin-session-lifetime-rollbacks'
        vault.mkdir(mode=0o700,exist_ok=True)
        assert vault.resolve()==vault and vault.stat().st_uid==0 and vault.stat().st_mode&0o777==0o700
        release=transaction['Release'](ROOT,tuple(manifest),manifest,vault/('refund-platform-review-'+str(os.getpid())))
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
            global stage
            stage=511
            startup.verify_started(healthy)
            stage=512
            assert read_url(ui_url)==after_ui
            stage=513
            prove_refunds()
            assert all(digest((ROOT/path).read_bytes())==data['after'] for path,data in manifest.items())
            assert_denied()
        def verify_restored():
            if startup.child is not None:
                startup.verify_started(healthy)
            else:
                startup.verify_old()
                assert healthy()
            assert read_url(ASSET)==live and read_url(ui_url)==public_ui
        stage=502
        assert native_health()
        rollback=Path(tempfile.mkdtemp(prefix='native-refund-read-',dir=vault))
        with (rollback/native.name).open('xb') as backup:
            os.fchmod(backup.fileno(),0o600)
            backup.write(native_before);backup.flush();os.fsync(backup.fileno())
        assert (rollback/native.name).read_bytes()==native_before and native.read_bytes()==native_before
        try:
            put_native(native_after)
            restart_native()
            stage=503
            release.apply(verify_old,startup.signal_old,lambda:startup.wait_old(35),startup.start,
                          startup.stop_candidate,verify_candidate,verify_restored)
        except BaseException:
            assert native.read_bytes()==native_after
            put_native(native_before)
            restart_native()
            raise

    stage=0
except Exception as fault:
    if stage == 1:
        stage=adapter.get('failure_code',lambda e:100+e.__traceback__.tb_lineno)(fault)
finally:
    Path(__file__).with_name('receipt').write_text(str(stage))
    if startup is not None:startup.close()
PY
systemd-run -q --unit="xj-f-community-management-${work##*.}" -p KillMode=process -p RemainAfterExit=yes /usr/bin/python3.11 -IB "$work/driver.py"
for i in {1..40}; do [[ -s "$work/receipt" ]] && break; sleep 1; done
[[ -s "$work/receipt" ]] || exit 1
read -r stage < "$work/receipt" || true
[[ $stage == 0 ]] || { printf 'F_ASSEMBLY_PHASE HANDOFF RuntimeError %s\n' "$stage"; exit 1; }
