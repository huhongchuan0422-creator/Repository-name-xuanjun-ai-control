"""Use the native host to prepare or transition the exact community read bindings."""

import json
from pathlib import Path
import runpy
import sys
from types import SimpleNamespace


def main():
    command, root, old_path, next_path, keys, wechat, migration_path = sys.argv[1:]
    sys.path.insert(0, root)
    from scripts.community_admin_authority import CHANNEL
    from scripts.community_admin_route_gate import configure_admin_routes
    from scripts.community_platform_host import PlatformHost
    from scripts.community_saas_phase2 import Principal

    migration = runpy.run_path(migration_path)
    old = json.loads(Path(old_path).read_bytes())
    principals = {key: Principal(value['tenant_id'], value['role'])
                  for key, value in old['principals'].items()}
    original = old['community_admin_authority']
    if command == 'prepare':
        runtime = SimpleNamespace(bindings={principals[name]: value for name, value in old['bindings'].items()})
        updated = migration['prepare_existing_read_bindings'](original, runtime, principals)
        assert updated != original
        print(json.dumps(dict(old, community_admin_authority=updated), ensure_ascii=False))
        return

    new = json.loads(Path(next_path).read_bytes())
    candidate = new['community_admin_authority']
    assert new == dict(old, community_admin_authority=candidate)
    reverse = command in ('restore', 'verify_after')
    current_path = next_path if reverse else old_path
    before, after = (candidate, original) if reverse else (original, candidate)
    with PlatformHost.open(current_path, keys, wechat) as host:
        authority = host.center.community_admin_authority
        assert authority.manifest_sha == before['manifest_sha']
        subjects = [row[0] for row in host.center.db.execute(
            'SELECT subject_idx FROM links WHERE channel=? AND project=? AND active=1',
            (CHANNEL, authority.project))]
        records = {uid: authority.authority(uid) for uid in subjects}
        root_uid, = (uid for uid, record in records.items() if record['kind']=='ROOT')
        if command in ('verify_before', 'verify_after'):
            return
        assert command in ('apply', 'restore')
        runtime = host.persistence.runtime
        count = migration['migrate_directory_authority'](
            host.center, before, after, runtime, principals, root_uid, existing_reads_only=True,
            rollback_existing_reads=command=='restore',
        )
        assert count == len(records)
        configure_admin_routes(host.center, runtime, principals, after)
        authority = host.center.community_admin_authority
        assert all(authority.authority(uid)==dict(record, manifest_sha=authority.manifest_sha,
                   scope_binding_sha=authority.scope_binding_sha) for uid, record in records.items())
        assert {'platform_community_directory', 'platform_community_finance'} <= {
            item['workspace'] for item in migration['directory_session_workspaces'](
                host.center, authority.authority(root_uid))
        }


if __name__ == '__main__':
    try:
        main()
    except Exception:
        raise SystemExit(1) from None
