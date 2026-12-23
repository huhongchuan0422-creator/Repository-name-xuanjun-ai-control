#!/usr/bin/bash
set -euo pipefail
work=$(mktemp -d /run/xj-f-read-catalog.XXXXXX)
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
BASE='799b0619320e5d6c6ee0216ab76fc35ded649da3204c46b08a682e1d3d0b0268'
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

def upgrade(source):
    pattern = r"""and\s+set\(template\.get\((['"])operations\1,\s*(?:\(\)|\[\])\)\)\s*==\s*set\(ops\)"""
    replacements = tuple(re.finditer(pattern, source))
    if len(replacements) != 1:
        raise ValueError('EXACT_COMMUNITY_SESSION_CATALOG_REQUIRED')
    match, = replacements
    before = source[:match.start()]
    after = source[match.end():]
    if not all(name in before for name in ('platform_community_directory', 'platform_community_finance')):
        raise ValueError('EXACT_COMMUNITY_SESSION_SCOPE_REQUIRED')
    replacement = (
        "and set(template.get('operations', ())) in (set(ops), set(ops) | "
        "{'platform_community_directory': {'members'}, "
        "'platform_community_finance': {'community_refunds'}}.get(name, set()))"
    )
    result = before + replacement + after
    ast.parse(result)
    return result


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
        markup_path='scripts/community_web_session.py'
        markup_file=ROOT/markup_path
        assert markup_file.resolve()==markup_file
        original=markup_file.read_bytes()
        proposed=upgrade(original.decode()).encode()
        compile(proposed,markup_path,'exec')
        ui=ASSET.rsplit('/',1)[0]
        session_url=ui+'/web-session.js'
        page_url=ui+'/portal'
        before_session=read_url(session_url)
        before_page=read_url(page_url)
        meta=markup_file.stat()
        assert stat.S_ISREG(meta.st_mode)
        if meta.st_nlink>1:
            # Detach this pathname by copying the same bytes and mode. The
            # release runs its ordinary single-link backup check afterwards.
            fd,name=tempfile.mkstemp(prefix='.private-login-renderer-',dir=markup_file.parent)
            try:
                with os.fdopen(fd,'wb') as output:
                    os.fchown(output.fileno(),meta.st_uid,meta.st_gid)
                    os.fchmod(output.fileno(),stat.S_IMODE(meta.st_mode))
                    output.write(original)
                    output.flush()
                    os.fsync(output.fileno())
                assert markup_file.stat().st_ino==meta.st_ino and markup_file.read_bytes()==original
                os.replace(name,markup_file)
            finally:
                Path(name).unlink(missing_ok=True)
        assert markup_file.stat().st_nlink==1 and markup_file.read_bytes()==original
        candidates={markup_path:proposed}
        manifest={key:{'before':digest((ROOT/key).read_bytes()),'candidate':value,'after':digest(value)}
                  for key,value in candidates.items()}
        vault=ROOT.parent/'f-admin-session-lifetime-rollbacks'
        vault.mkdir(mode=0o700,exist_ok=True)
        assert vault.resolve()==vault and vault.stat().st_uid==0 and vault.stat().st_mode&0o777==0o700
        release=transaction['Release'](ROOT,tuple(candidates),manifest,vault/('read-catalog-'+str(os.getpid())))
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
            assert read_url(ASSET)==live and (ROOT/markup_path).read_bytes()==proposed
            assert read_url(session_url)==before_session
            page=read_url(page_url)
            assert page==before_page
            assert b'<form method="post">' in page and '<button type="submit" disabled>登录</button>'.encode() in page
            assert_denied()
        def verify_restored():
            if startup.child is not None:
                startup.verify_started(healthy)
            else:
                startup.verify_old()
                assert healthy()
            assert read_url(ASSET)==live and read_url(session_url)==before_session
        release.apply(verify_old,startup.signal_old,lambda:startup.wait_old(35),startup.start,
                      startup.stop_candidate,verify_candidate,verify_restored)
    stage=0
except Exception as fault:
    stage=adapter.get('failure_code',lambda e:100+e.__traceback__.tb_lineno)(fault)
finally:
    Path(__file__).with_name('receipt').write_text(str(stage))
    if startup is not None:startup.close()
PY
systemd-run -q --unit="xj-f-read-catalog-${work##*.}" -p KillMode=process -p RemainAfterExit=yes /usr/bin/python3.11 -IB "$work/driver.py"
for i in {1..40}; do [[ -s "$work/receipt" ]] && break; sleep 1; done
[[ -s "$work/receipt" ]] || exit 1
read -r stage < "$work/receipt" || true
[[ $stage == 0 ]] || { printf 'F_ASSEMBLY_PHASE HANDOFF RuntimeError %s\n' "$stage"; exit 1; }
