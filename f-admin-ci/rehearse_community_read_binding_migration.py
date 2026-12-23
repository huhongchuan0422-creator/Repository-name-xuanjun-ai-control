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


ROOT = Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
SOCKET = '/run/xuanjun-community-preview/preview.sock'


def listener():
    inodes = {'socket:[' + line.split()[6] + ']'
              for line in Path('/proc/net/unix').read_text().splitlines() if line.endswith(' ' + SOCKET)}
    matches = []
    for process in Path('/proc').glob('[0-9]*'):
        try:
            if (process / 'cwd').resolve() == ROOT and any(
                os.readlink(fd) in inodes for fd in (process / 'fd').iterdir()
            ):
                matches.append(process)
        except OSError:
            continue
    [process] = matches
    return process


def copy_database(source, target):
    with sqlite3.connect(source.resolve(strict=True).as_uri() + '?mode=ro', uri=True, timeout=5) as before:
        with sqlite3.connect(target, timeout=5) as after:
            before.backup(after)


WORKER = """
import json
from pathlib import Path
import runpy
import sys

stage=20
try:
    source, plan_path, keys, wechat, candidate = sys.argv[1:]
    sys.path.insert(0, source)
    from scripts.community_admin_authority import CHANNEL
    from scripts.community_admin_route_gate import configure_admin_routes
    from scripts.community_platform_host import PlatformHost
    from scripts.community_saas_phase2 import Principal
    api = runpy.run_path(candidate)
    stage=21
    with PlatformHost.open(plan_path, keys, wechat) as host:
        stage=22
        config = host.plan['community_admin_authority']
        runtime = host.persistence.runtime
        principals = {key: Principal(value['tenant_id'], value['role'])
                      for key, value in host.plan['principals'].items()}
        old = host.center.community_admin_authority
        subjects = [row[0] for row in host.center.db.execute(
            'SELECT subject_idx FROM links WHERE channel=? AND project=? AND active=1', (CHANNEL, old.project))]
        records = {uid: old.authority(uid) for uid in subjects}
        root, = (uid for uid, record in records.items() if record['kind']=='ROOT')
        next_config = api['prepare_existing_read_bindings'](config, runtime, principals)
        stage=23
        assert api['migrate_directory_authority'](host.center, config, next_config, runtime,
                                                  principals, root, existing_reads_only=True)==len(records)
        configure_admin_routes(host.center, runtime, principals, next_config)
        authority = host.center.community_admin_authority
        assert all(authority.authority(uid)==dict(record, manifest_sha=authority.manifest_sha,
                   scope_binding_sha=authority.scope_binding_sha) for uid, record in records.items())
        assert {'platform_community_directory', 'platform_community_finance'} <= {
            item['workspace'] for item in api['directory_session_workspaces'](host.center, authority.authority(root))
        }
        stage=24
        assert api['migrate_directory_authority'](host.center, next_config, config, runtime, principals,
            root, existing_reads_only=True, rollback_existing_reads=True)==len(records)
        configure_admin_routes(host.center, runtime, principals, config)
        assert all(host.center.community_admin_authority.authority(uid)==record
                   for uid, record in records.items())
    print('F_PORTAL_CONTROLLER_HELPER report_authority_native_migration_and_rollback_passed')
except Exception as error:
    import traceback
    trace = traceback.extract_tb(error.__traceback__)
    files = {
        'community_platform_host.py': 300,
        'community_mini_host_config.py': 500,
        'community_persistent_runtime.py': 700,
    }
    pinpoint = next((files[Path(frame.filename).name]+frame.lineno for frame in reversed(trace)
                     if Path(frame.filename).name in files), stage)
    print('F_ASSEMBLY_PHASE HANDOFF RuntimeError', pinpoint)
    raise SystemExit(1)
"""


def main(candidate_url, digest):
    process = listener()
    uid, gid = process.stat().st_uid, process.stat().st_gid
    assert uid > 0 and gid > 0
    argv = [os.fsdecode(part) for part in (process / 'cmdline').read_bytes().split(b'\0') if part]

    def option(name):
        return next((arg.partition('=')[2] for arg in argv if arg.startswith(name+'=')), None) or argv[argv.index(name)+1]

    plan = json.loads(Path(option('--plan')).read_bytes())
    assert plan['socket_path'] == SOCKET
    with urlopen(candidate_url, timeout=8) as stream:
        candidate = stream.read(32769)
    assert len(candidate) <= 32768 and hashlib.sha256(candidate).hexdigest() == digest
    with tempfile.TemporaryDirectory(prefix='xj-community-read-rehearsal-', dir='/var/lib') as location:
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
            '--unit=xj-community-read-rehearsal-'+str(os.getpid()),
            '--property=NoNewPrivileges=yes', '--property=PrivateNetwork=yes',
            '--property=ProtectSystem=strict', '--property=RestrictAddressFamilies=AF_UNIX',
            '--property=ReadWritePaths='+str(shadow), '--property=WorkingDirectory='+str(ROOT),
            '--property=UMask=0077', *mounts, '/usr/bin/python3.11', '-IB',
            str(shadow/'drop_uid.py'), str(uid), str(gid),
            argv[0], '-IB', str(shadow/'rehearse.py'), str(ROOT), str(shadow/'plan.json'), keys,
            wechat, str(shadow/'migration.py')
        ], capture_output=True, timeout=80)
        for line in result.stdout.decode(errors='replace').splitlines():
            if line == 'F_PORTAL_CONTROLLER_HELPER report_authority_native_migration_and_rollback_passed':
                print(line, flush=True)
            if re.fullmatch(r'F_ASSEMBLY_PHASE HANDOFF RuntimeError [0-9]{1,4}', line):
                print(line, flush=True)
        if result.returncode and b'F_ASSEMBLY_PHASE' not in result.stdout:
            tail = result.stderr.decode(errors='replace')
            status = re.search(r'status[=/ :]+([0-9]{1,3})', tail, re.IGNORECASE)
            boot_issues = ('Failed to start', 'Failed to connect', 'not found', 'Permission denied',
                           'unrecognized option', 'Failed to open')
            stage = 400 + int(status[1]) if status else next(
                (26 + index for index, word in enumerate(boot_issues) if word.lower() in tail.lower()), 25)
            print('F_ASSEMBLY_PHASE HANDOFF RuntimeError', stage, flush=True)
        return result.returncode


if __name__ == '__main__':
    try:
        raise SystemExit(main(*sys.argv[1:]))
    except Exception as error:
        import traceback
        frame = traceback.extract_tb(error.__traceback__)[-1]
        print('F_ASSEMBLY_PHASE HANDOFF RuntimeError', 100 + frame.lineno, flush=True)
        raise SystemExit(1) from None
