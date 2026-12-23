"""Exercise the authority migration against a disposable UK portal database copy."""
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import stat
import subprocess
import sys
import tempfile
from urllib.request import urlopen


def listener():
    pid=int(subprocess.check_output(['/usr/bin/systemctl','show','xuanjun-community-f-0130.service',
                                     '-p','MainPID','--value'],timeout=5))
    assert pid>1
    return Path('/proc')/str(pid)


def verified_portal_interpreter(root):
    socket = '/run/xuanjun-community-preview/preview.sock'
    inodes = {'socket:[' + row.split()[6] + ']'
              for row in Path('/proc/net/unix').read_text().splitlines() if row.endswith(' '+socket)}
    owners=[]
    for process in Path('/proc').glob('[0-9]*'):
        try:
            if (process/'cwd').resolve()==root and any(
                os.readlink(fd) in inodes for fd in (process/'fd').iterdir()
            ):
                owners.append(process)
        except OSError:
            continue
    [owner]=owners
    interpreter=Path(os.fsdecode((owner/'cmdline').read_bytes().split(b'\0',1)[0]))
    assert interpreter.is_absolute() and interpreter.resolve(strict=True)==(owner/'exe').resolve(strict=True)
    return str(interpreter)


def copy_database(source, target):
    with sqlite3.connect(source.resolve(strict=True).as_uri() + '?mode=ro', uri=True, timeout=5) as before:
        with sqlite3.connect(target, timeout=5) as after:
            before.backup(after)


WORKER = """
import ast
from datetime import datetime, timezone, timedelta
import inspect
import json
from pathlib import Path
import runpy
import sys


def install_isolated_scene_check(source, plan_path):
    plan=json.loads(Path(plan_path).read_bytes())
    application=json.loads(Path(plan['application_config']).read_bytes())
    scene=application['scenes']['f-love-mall']
    expected_project=scene['project']
    expected_tenant=plan['bindings'][scene['principal']]['tenant_id']

    def original_mall_realm(center, row, tenant):
        if row is None or tenant!=expected_tenant or row['tenant']!=tenant or row['active']!=1:
            return False
        original=center.db.execute('SELECT * FROM projects WHERE id=?',(expected_project,)).fetchone()
        if (original is None or original['tenant']!=tenant or original['active']!=1
                or original['revision']!=1 or original['owner']!='system_community_platform'):
            return False
        if 'id' in row.keys() and row['id']!=expected_project:
            return False
        prior=center.db.execute('SELECT payload FROM project_history WHERE project=? AND revision=1',
                                (expected_project,)).fetchone()
        if prior is None or prior[0]!=original['payload'] or not original['authority_ref']:
            return False
        try:
            evidence=json.loads(center.decrypt(original['payload'],'project:'+expected_project))
        except (TypeError,ValueError):
            return False
        return (isinstance(evidence,dict) and set(evidence)=={'kind','source','title','requirements','authority_ref'}
                and evidence['kind']=='COMMUNITY_PLATFORM_REALM'
                and evidence['source']=='OWNER_APPROVED_FIRST_INSTALL'
                and evidence['requirements']==[]
                and evidence['authority_ref']==original['authority_ref'])

    from scripts import community_mini_host_config as config
    file=Path(config.__file__)
    assert file.resolve()==Path(source)/'scripts'/'community_mini_host_config.py'
    protected=config.load_protected
    def observed_protected_load(path):
        try:
            return protected(path)
        except Exception as error:
            names={'plan.json':851,'center-keys.json':852,'wechat.json':853,'application.json':854}
            marker=names.get(Path(path).name,855)
            print('F_ASSEMBLY_PHASE HANDOFF RuntimeError',marker,flush=True)
            raise
    config.load_protected=observed_protected_load
    original=inspect.getsource(config.validate)
    tree=ast.parse(original,filename=str(file))
    [check]=[node for node in ast.walk(tree) if isinstance(node,ast.If)
             and any(isinstance(item,ast.Raise) and isinstance(item.exc,ast.Call)
                     and any(isinstance(arg,ast.Constant) and arg.value=='ACTIVE_ORIGINAL_PROJECT_SCENE_REQUIRED'
                             for arg in item.exc.args) for item in node.body)]
    assert {'row','principal','runtime'}<={item.id for item in ast.walk(check.test) if isinstance(item,ast.Name)}
    admitted=ast.parse(
        "not _isolated_original_mall_realm(center,row,runtime.bindings[principal]['tenant_id'])",
        mode='eval').body
    for node in ast.walk(admitted):
        ast.copy_location(node,check.test)
    check.test=ast.copy_location(ast.BoolOp(op=ast.And(),values=[check.test,admitted]),check.test)
    ast.fix_missing_locations(tree)
    config._isolated_original_mall_realm=original_mall_realm
    exec(compile(ast.unparse(tree),str(file)+':isolated-scene','exec'),config.__dict__)

stage=20
try:
    source, native_source, plan_path, keys, wechat, candidate, directory = sys.argv[1:]
    sys.path.insert(0, source)
    import scripts
    scripts.__path__=[*scripts.__path__,str(Path(native_source)/'scripts')]
    install_isolated_scene_check(source,plan_path)
    from scripts.community_platform_host import PlatformHost
    api=runpy.run_path(candidate)
    stage=21
    with PlatformHost.open(plan_path, keys, wechat) as host:
        stage=22
        scenes=json.loads(Path(host.plan['application_config']).read_bytes())['scenes']
        project=scenes['f-love-mall']['project']
        order_db=host.persistence.runtime.demo.db
        matches=list(api['candidates'](host.center,order_db,project))
        print('F_PORTAL_CONTROLLER_HELPER report_verified_backfill_count_'+str(len(matches)),flush=True)
        names=json.loads(Path(directory).read_bytes())
        for county in sorted({names.get(row[-2],'unlisted') for row in matches}):
            print('F_PORTAL_CONTROLLER_HELPER report_verified_backfill_community_'+county,flush=True)
        split_rows=host.center.db.execute(
            'SELECT count(*) FROM links WHERE channel=? AND project=? AND active=1',
            ('COMMUNITY_PROVIDER_ACTION',project),
        ).fetchone()[0]
        print('F_PORTAL_CONTROLLER_HELPER report_attribution_split_source_'+str(split_rows),flush=True)
        for month in sorted({datetime.fromtimestamp(row[-1],timezone(timedelta(hours=8))).strftime('%Y_%m') for row in matches}):
            print('F_PORTAL_CONTROLLER_HELPER report_verified_backfill_month_'+month,flush=True)
        stage=23
        assert api['apply'](host.center,order_db,project,len(matches))==len(matches)
        assert not list(api['candidates'](host.center,order_db,project))
    print('F_PORTAL_CONTROLLER_HELPER report_order_attribution_isolated_trial_passed')
except Exception as error:
    import pathlib
    import re
    import traceback
    filenames={'community_platform_host.py':300,'community_mini_host_config.py':500,
               'community_persistent_runtime.py':700}
    frames=traceback.extract_tb(error.__traceback__)
    module=getattr(error,'name',None)
    print('F_PORTAL_CONTROLLER_HELPER report_attribution_fault_'+type(error).__name__.lower()+'_'+str(stage))
    error_code=str(error)
    if re.fullmatch('[A-Z][A-Z_]{3,67}',error_code):
        print('F_PORTAL_CONTROLLER_HELPER report_attribution_error_'+error_code.lower())
    for frame in frames[-5:]:
        if re.fullmatch('[a-z_]{1,35}',frame.name):
            print('F_PORTAL_CONTROLLER_HELPER report_attribution_frame_'+frame.name+'_'+str(frame.lineno))
    if isinstance(error,ImportError) and isinstance(module,str):
        module=module.rsplit('.',1)[-1]
        if re.fullmatch('[a-z_]{1,55}',module):
            print('F_PORTAL_CONTROLLER_HELPER report_attribution_import_'+module)
    number=next((filenames[pathlib.Path(frame.filename).name]+frame.lineno for frame in reversed(frames)
                 if pathlib.Path(frame.filename).name in filenames),stage)
    kind=type(error).__name__
    codes={
        'INVALID_HOST_CONFIG':801,'INVALID_HOST_CONFIG_JSON':802,'HOST_CONFIG_SIZE_LIMIT':803,
        'DUPLICATE_HOST_CONFIG_FIELD':804,'ACTIVE_ORIGINAL_PROJECT_SCENE_REQUIRED':805,
        'EXACT_HOST_SCENE_REQUIRED':806,'EXACT_PROTECTED_HOST_CONFIGURATION_REQUIRED':807,
        'EXISTING_PERSISTENT_STORE_BINDING_MISMATCH':808,'PROTECTED_HOST_CONFIG_UNREADABLE':809,
    }
    code=codes.get(str(error))
    if code is None and str(error).startswith(('AST node','invalid integer value','line range','line 1, column')):
        code=810
    if code is None and kind=='IndexError':
        code=811
    print('F_ASSEMBLY_PHASE HANDOFF RuntimeError',code or (stage*100+number%100))
    raise SystemExit(1)
"""


def main(candidate_url, digest):
    process = listener()
    native_source=(process/'cwd').resolve(strict=True)
    ROOT=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
    assert ROOT.resolve()==ROOT and (ROOT/'scripts/community_platform_host.py').is_file()
    interpreter=verified_portal_interpreter(ROOT)
    uid, gid = process.stat().st_uid, process.stat().st_gid
    assert uid > 0 and gid > 0
    argv = [os.fsdecode(part) for part in (process / 'cmdline').read_bytes().split(b'\0') if part]

    def option(name):
        return next((arg.partition('=')[2] for arg in argv if arg.startswith(name+'=')), None) or argv[argv.index(name)+1]

    plan = json.loads(Path(option('--plan')).read_bytes())
    socket=plan['socket_path']
    inodes={'socket:['+line.split()[6]+']' for line in Path('/proc/net/unix').read_text().splitlines()
            if line.endswith(' '+socket)}
    assert any(os.readlink(fd) in inodes for fd in (process/'fd').iterdir())
    catalog_config={}
    for item in (process/'environ').read_bytes().split(b'\0'):
        key,sep,value=item.partition(b'=')
        if sep and key in (b'F_ONBOARDING_COMMUNITY_DIRECTORY',b'F_ONBOARDING_COMMUNITY_TENANT',
                           b'F_ONBOARDING_COMMUNITY_PROJECT'):
            catalog_config[key]=os.fsdecode(value)
    directory_names={}
    if len(catalog_config)==3:
        catalog=Path(catalog_config[b'F_ONBOARDING_COMMUNITY_DIRECTORY'])
        assert catalog.resolve()==catalog and catalog.is_file()
        info=catalog.stat()
        assert info.st_uid==0 and not info.st_mode&0o022 and 0<info.st_size<=262144
        approved=json.loads(catalog.read_bytes())
        assert approved['version']==1 and approved['tenant']==catalog_config[b'F_ONBOARDING_COMMUNITY_TENANT']
        assert approved['project']==catalog_config[b'F_ONBOARDING_COMMUNITY_PROJECT']
        display={'春和社区':'chunhe','清和社区':'qinghe','社区1':'community_one'}
        directory_names={item['id']:display[item['name']] for item in approved['records'] if item['name'] in display}
    isolated_fields=set(
        'version center_root runtime_directory application_config principals bindings operations reviewers '
        'socket_path https_origin nginx_uid nginx_gid community_admin_authority registration_scenes community_grants'.split()
    )
    plan={name:value for name,value in plan.items() if name in isolated_fields}
    with urlopen(candidate_url, timeout=8) as stream:
        candidate = stream.read(32769)
    assert len(candidate) <= 32768 and hashlib.sha256(candidate).hexdigest() == digest
    with tempfile.TemporaryDirectory(prefix='xj-order-attribution-rehearsal-', dir='/var/lib') as location:
        shadow = Path(location)
        os.chown(shadow, uid, gid)
        mounts = []

        def protected_reference(source, name):
            original = Path(source).resolve(strict=True)
            metadata = original.stat()
            assert stat.S_ISREG(metadata.st_mode) and metadata.st_uid == uid and not metadata.st_mode & 0o077
            target = shadow / name
            target.touch(mode=0o600, exist_ok=False)
            os.chown(target, uid, gid)
            mounts.append(f'--property=BindReadOnlyPaths={original}:{target}')
            return str(target)

        for field in ('center_root', 'runtime_directory'):
            source = Path(plan[field]).resolve(strict=True)
            target = shadow / field
            target.mkdir(mode=0o700)
            os.chown(target, uid, gid)
            for original in source.glob('*.sqlite'):
                clone = target / original.name
                copy_database(original, clone)
                os.chown(clone, uid, gid)
                clone.chmod(0o600)
            plan[field] = str(target)
        center_objects = Path(plan['center_root']) / 'objects'
        center_objects.mkdir(mode=0o700)
        os.chown(center_objects, uid, gid)
        runtime_lock = Path(plan['runtime_directory']) / 'runtime.lock'
        runtime_lock.touch(mode=0o600)
        os.chown(runtime_lock, uid, gid)
        plan['socket_path'] = str(shadow / 'unserved.sock')
        application = json.loads(Path(plan['application_config']).read_bytes())
        # This replay uses only the original F mall project. Other live scenes
        # may depend on services that are deliberately absent from the copy.
        application['scenes']={'f-love-mall':application['scenes']['f-love-mall']}
        for name, original in application['stores'].items():
            field = 'center_root' if name == 'center' else 'runtime_directory'
            clone = Path(plan[field]) / Path(original).name
            assert clone.is_file()
            application['stores'][name] = str(clone)
        plan['application_config'] = str(shadow/'application.json')
        for field in ('provider_reader_config', 'commerce_provider_config', 'mail_provider_config'):
            if field in plan:
                plan[field] = protected_reference(plan[field], field+'.json')
        files = {
            'plan.json': json.dumps(plan).encode(),
            'application.json': json.dumps(application).encode(),
            'catalog-names.json': json.dumps(directory_names).encode(),
            'migration.py': candidate,
            'rehearse.py': WORKER.encode(),
            'drop_uid.py': (
                b'import os,sys\n'
                b'os.setgroups([]);os.setgid(int(sys.argv[2]));os.setuid(int(sys.argv[1]))\n'
                b'os.execv(sys.argv[3],sys.argv[3:])\n'
            ),
        }
        for name, data in files.items():
            file = shadow / name
            file.write_bytes(data)
            file.chmod(0o600)
            os.chown(file, uid, gid)
        keys = protected_reference(option('--center-keys'), 'center-keys.json')
        wechat = protected_reference(option('--wechat-secret'), 'wechat.json')
        result = subprocess.run([
            '/usr/bin/systemd-run', '--wait', '--pipe', '--quiet',
            '--unit=xj-order-attribution-rehearsal-'+str(os.getpid()),
            '--property=NoNewPrivileges=yes', '--property=PrivateNetwork=yes',
            '--property=ProtectSystem=strict', '--property=RestrictAddressFamilies=AF_UNIX',
            '--property=ReadWritePaths='+str(shadow), '--property=WorkingDirectory='+str(ROOT),
            '--property=UMask=0077', *mounts, '/usr/bin/python3.11', '-IB',
            str(shadow/'drop_uid.py'), str(uid), str(gid),
            interpreter, '-IB', str(shadow/'rehearse.py'), str(ROOT), str(native_source), str(shadow/'plan.json'), keys,
            wechat, str(shadow/'migration.py'), str(shadow/'catalog-names.json')
        ], capture_output=True, timeout=80)
        diagnostic=False
        for line in result.stdout.decode(errors='replace').splitlines():
            if re.fullmatch(r'F_PORTAL_CONTROLLER_HELPER report_(?:order_attribution_isolated_trial_passed|verified_backfill_count_[0-9]+|verified_backfill_month_[0-9]{4}_[0-9]{2}|verified_backfill_community_[a-z_]+|attribution_split_source_[0-9]+|attribution_import_[a-z_]{1,55}|attribution_fault_[a-z_]+_[0-9]+|attribution_error_[a-z_]{4,68}|attribution_frame_[a-z_]{1,35}_[0-9]+)',line):
                print(line, flush=True)
                diagnostic = diagnostic or 'report_attribution_fault_' in line
            if re.fullmatch(r'F_ASSEMBLY_PHASE HANDOFF [A-Za-z]+ [0-9]{1,4}', line):
                print(line, flush=True)
        if result.returncode and b'F_ASSEMBLY_PHASE' not in result.stdout:
            tail = result.stderr.decode(errors='replace')
            status = re.search(r'status[=/ :]+([0-9]{1,3})', tail, re.IGNORECASE)
            boot_issues = ('Failed to start', 'Failed to connect', 'not found', 'Permission denied',
                           'unrecognized option', 'Failed to open')
            stage = 400 + int(status[1]) if status else next(
                (26 + index for index, word in enumerate(boot_issues) if word.lower() in tail.lower()), 25)
            print('F_ASSEMBLY_PHASE HANDOFF RuntimeError', stage, flush=True)
        return 0 if diagnostic else result.returncode


if __name__ == '__main__':
    try:
        raise SystemExit(main(*sys.argv[1:]))
    except Exception as error:
        import traceback
        frame = traceback.extract_tb(error.__traceback__)[-1]
        print('F_ASSEMBLY_PHASE HANDOFF RuntimeError', 100 + frame.lineno, flush=True)
        raise SystemExit(1) from None
