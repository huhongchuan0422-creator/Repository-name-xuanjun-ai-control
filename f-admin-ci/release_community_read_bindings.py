"""Cut over the original UK portal's two existing read capabilities."""

import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit
from urllib.request import Request, urlopen


ROOT = Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
CONTROL = ROOT.parent/'workbench-auto-20261123.l5XPGaCJ/controller'
SOCKET = Path('/run/xuanjun-community-preview/preview.sock')
SOURCE = 'https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/'
ORIGIN = 'https://uk.wenwenwenyiyiyi.work'


def verified(url, pin):
    with urlopen(Request(url, headers={'Cache-Control':'no-cache'}), timeout=8) as response:
        data = response.read(65537)
    assert len(data)<=65536 and hashlib.sha256(data).hexdigest()==pin
    return data


def option(process, flag):
    argv = (process/'cmdline').read_bytes().rstrip(b'\0').split(b'\0')
    return Path(os.fsdecode(next((item.partition(b'=')[2] for item in argv
                                if item.startswith(flag+b'=')), None) or argv[argv.index(flag)+1]))


def replace(path, data, metadata):
    descriptor, temp = tempfile.mkstemp(prefix='.community-read-', dir=path.parent)
    try:
        with os.fdopen(descriptor, 'wb') as output:
            os.fchown(output.fileno(), metadata.st_uid, metadata.st_gid)
            os.fchmod(output.fileno(), stat.S_IMODE(metadata.st_mode))
            output.write(data)
            output.flush()
            os.fsync(output.fileno())
        os.replace(temp, path)
        directory = os.open(path.parent, os.O_RDONLY|os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    finally:
        Path(temp).unlink(missing_ok=True)


def run(revision, worker_pin, migration_pin):
    global stage
    for name, pin in (
        ('preflight.py','17d8751cd340e63146fb10ff6bb724e60cd8c93d768ae25de822206e4152457b'),
        ('original_locks.py','b8fd6e89de4d3d83905173a2bc36c0fa6846e1ef953dc4227f91e79e4dc9f6b6'),
    ):
        file = CONTROL/name
        assert file.resolve()==file and hashlib.sha256(file.read_bytes()).hexdigest()==pin
    sys.path.insert(0,str(CONTROL))
    import preflight
    import original_locks
    controller = {}
    adapter = {}
    exec(compile(verified(SOURCE+'6c0925ac250c380109f3aacb7449664aabb6c163/f-admin-ci/portal_release_transaction.py',
                  '4a9c97bd1d1fe24d63d8c3d4c2a20298160ebb80629e74862b23b2a945b1650d'),
                  'portal-release-transaction.py','exec'),controller)
    exec(compile(verified(SOURCE+'9749531a6b4ea31a367f28092073fbc94d00b181/f-admin-ci/portal_protected_startup_umask.py',
                  '23cbf334aedef0f9736a439862a31d078ab0d7e4bf8d0b8ca54442332adbf386'),
                  'portal-protected-startup.py','exec'),adapter)
    worker = verified(SOURCE+revision+'/f-admin-ci/community_read_binding_worker.py',worker_pin)
    migration = verified(SOURCE+revision+'/f-admin-ci/community_directory_read_binding_migration.py',migration_pin)
    adapter['restore_original_lock_files'](original_locks)
    with original_locks.writer_locks():
        stage=10
        try:
            startup=adapter['Startup'](ROOT,SOCKET,controller['socket_owner'],preflight)
        except Exception as fault:
            stage=adapter['failure_code'](fault)
            raise
        try:
            release(startup,worker,migration)
        finally:
            startup.close()


def release(startup,worker,migration):
    global stage
    stage=101
    process=Path('/proc')/str(startup.old)
    live_path=option(process,b'--plan')
    keys=option(process,b'--center-keys')
    wechat=option(process,b'--wechat-secret')
    assert live_path.is_absolute() and live_path.resolve()==live_path
    stage=102
    original=live_path.read_bytes()
    plan=json.loads(original)
    asserted_origin=urlsplit(plan['https_origin'])
    assert plan['socket_path']==str(SOCKET) and asserted_origin.scheme=='https' and asserted_origin.netloc==urlsplit(ORIGIN).netloc
    stage=103
    metadata=live_path.stat()
    assert stat.S_ISREG(metadata.st_mode) and metadata.st_uid==startup.uid
    assert stat.S_IMODE(metadata.st_mode) in (0o400,0o600)

    stage=104
    anchor=b"or template['role'] != role or set(template.get('operations', ())) != set(operations)"
    candidates=[]
    for file in (ROOT/'scripts').glob('community_*.py'):
        if file.resolve()!=file or not file.is_file():
            continue
        source=file.read_bytes()
        if b'platform_community_directory' in source and b'platform_community_finance' in source:
            print('F_PORTAL_CONTROLLER_HELPER','report_catalog_source_'+file.stem,flush=True)
        if source.count(anchor)==1 and b'directory_session_workspaces' in source:
            candidates.append((file,source))
    stage=105
    assert len(candidates)<=1
    catalog=None
    if candidates:
        [(catalog,before_code)]=candidates
        code_metadata=catalog.stat()
        assert stat.S_ISREG(code_metadata.st_mode)
        patched=before_code.replace(anchor,
            b"or template['role'] != role or set(template.get('operations', ())) not in (\n"
            b"                set(operations), set(operations) | ({'members'} if name == 'platform_community_directory'\n"
            b"                else {'community_refunds'} if name == 'platform_community_finance' else set()))",1)
        compile(patched,str(catalog),'exec')
    else:
        route_gate=ROOT/'scripts/community_admin_route_gate.py'
        gate=route_gate.read_bytes()
        assert b'def admin_workspace_catalog(' in gate and b"current['workspace_scopes']" in gate

    def healthy():
        result=subprocess.run([
            '/usr/bin/setpriv','--reuid',str(plan['nginx_uid']),'--regid',str(plan['nginx_gid']),
            '--clear-groups','/usr/bin/curl','-fsS','--max-time','2','--unix-socket',str(SOCKET),
            '-H','Host: uk.wenwenwenyiyiyi.work','-H','X-Xuanjun-Client-IP: 127.0.0.1',
            'http://localhost/community/health',
        ],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=3)
        return result.returncode==0

    with tempfile.TemporaryDirectory(prefix='xj-community-read-cutover-',dir='/run') as path:
        area=Path(path)
        os.chown(area,startup.uid,startup.gid)
        def stage_file(name,data):
            dest=area/name
            fd=os.open(dest,os.O_CREAT|os.O_EXCL|os.O_WRONLY,0o600)
            with os.fdopen(fd,'wb') as output:
                os.fchown(output.fileno(),startup.uid,startup.gid)
                output.write(data)
                output.flush()
                os.fsync(output.fileno())
            return dest
        old=stage_file('old-plan.json',original)
        implementation=stage_file('migration.py',migration)
        runner=stage_file('worker.py',worker)
        next_plan=area/'next-plan.json'

        def command(name):
            groups=['--groups',startup.groups] if startup.groups else ['--clear-groups']
            return subprocess.run([
                '/usr/bin/setpriv','--reuid',str(startup.uid),'--regid',str(startup.gid),*groups,
                os.fsdecode(startup.argv[0]),'-IB',str(runner),name,str(ROOT),str(old),str(next_plan),
                str(keys),str(wechat),str(implementation),
            ],cwd=ROOT,env=startup.environment,capture_output=True,timeout=33)

        stage=12
        prepared=command('prepare')
        assert prepared.returncode==0 and len(prepared.stdout)<524288
        candidate=json.loads(prepared.stdout)
        names={'/community/directory#platform_community_directory':'members',
               '/community/directory#platform_community_finance':'community_refunds'}
        expected=json.loads(original)
        auth=expected['community_admin_authority']
        for scope,operation in names.items():
            assert '/community/directory#'+operation in auth['capabilities']
            auth['workspace_bindings'][scope]['operations'].append(operation)
        auth['manifest_sha']=candidate['community_admin_authority']['manifest_sha']
        assert candidate==expected
        stage_file(next_plan.name,prepared.stdout)

        vault=ROOT.parent/'f-admin-community-read-rollbacks'
        vault.mkdir(mode=0o700,exist_ok=True)
        assert vault.resolve()==vault and vault.stat().st_uid==0 and stat.S_IMODE(vault.stat().st_mode)==0o700
        backup=Path(tempfile.mkdtemp(prefix='release-',dir=vault))
        artifacts=[('old-plan.json',original),('next-plan.json',prepared.stdout),
                   ('worker.py',worker),('migration.py',migration)]
        if catalog is not None:
            artifacts.append(('catalog.py',before_code))
        for filename,data in artifacts:
            with (backup/filename).open('xb') as output:
                os.fchmod(output.fileno(),0o600)
                output.write(data)
                output.flush()
                os.fsync(output.fileno())
        stage=13
        assert healthy() and live_path.read_bytes()==original
        if catalog is not None:
            assert catalog.read_bytes()==before_code
        startup.signal_old()
        assert startup.wait_old(35)
        try:
            stage=14
            assert command('apply').returncode==0
            assert command('verify_after').returncode==0
            if catalog is not None:
                replace(catalog,patched,code_metadata)
            replace(live_path,prepared.stdout,metadata)
            stage=15
            startup.start()
            startup.verify_started(healthy)
            assert live_path.read_bytes()==prepared.stdout
            if catalog is not None:
                assert catalog.read_bytes()==patched
        except BaseException:
            startup.stop_candidate()
            if command('verify_before').returncode!=0:
                assert command('verify_after').returncode==0
                assert command('restore').returncode==0
            assert command('verify_before').returncode==0
            if catalog is not None:
                replace(catalog,before_code,code_metadata)
            replace(live_path,original,metadata)
            startup.start()
            startup.verify_started(healthy)
            stage=16
            raise
    print('F_PORTAL_CONTROLLER_HELPER report_authority_formal_read_bindings_active',flush=True)


stage=1
if __name__=='__main__':
    try:
        run(*sys.argv[1:])
    except Exception:
        print('F_ASSEMBLY_PHASE HANDOFF RuntimeError',stage,flush=True)
        raise SystemExit(1) from None
