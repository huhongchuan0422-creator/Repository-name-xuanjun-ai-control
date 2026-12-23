"""Prepare explicit directory scopes for the original community authority."""
from copy import deepcopy

from scripts.community_admin_authority import CHANNEL, CommunityAdminAuthority
from scripts.community_admin_route_gate import binding_digest
from scripts.pr122_customer_core import canonical, digest


DIRECTORY = '/community/directory'
PLATFORM_WRITES = ('platform_save', 'platform_pause')
ROUTE_INVENTORY_PIN = '0b2b7b887ba155175429eea4fce0417215e06c4e77b175932cb43a291c660725'
DIRECTORY_SCOPES = {
    'platform_community_directory': ('PLATFORM_OWNER', ('list', 'status', *PLATFORM_WRITES)),
    'community_registration': ('COMMUNITY_ADMIN', ('mine', 'status', 'register', 'update', 'submit')),
}
FINANCE_SCOPES = {
    'platform_community_finance': (
        'PLATFORM_OWNER',
        ('status', 'list', 'community_orders', 'community_earnings', 'community_receiver_list',
         'community_receiver_read', 'community_receiver_bind'),
    ),
}
EXISTING_READ_BINDINGS = {
    'platform_community_directory': 'members',
    'platform_community_finance': 'community_refunds',
}


def authority_manifest(capabilities, workspace_scopes, binding_sha):
    return digest(canonical({
        'capabilities': sorted(capabilities),
        'workspace_scopes': sorted(workspace_scopes),
        'scope_binding_sha': binding_sha,
    }))


def prepare_existing_read_bindings(config, runtime, principals):
    """Bind existing read capabilities to their original owner-only workspaces."""
    original_binding = binding_digest(config['workspace_bindings'], runtime, principals)
    if config['manifest_sha'] != authority_manifest(
        config['capabilities'], config['workspace_scopes'], original_binding
    ):
        raise ValueError('ORIGINAL_COMMUNITY_AUTHORITY_PIN_CHANGED')
    candidate = deepcopy(config)
    scopes = {**DIRECTORY_SCOPES, **FINANCE_SCOPES}
    for name, operation in EXISTING_READ_BINDINGS.items():
        key = DIRECTORY + '#' + name
        template = candidate['workspace_bindings'].get(key)
        role, original_operations = scopes[name]
        if (
            key not in config['workspace_scopes'] or not template
            or template['role'] != role
            or template['project'] != config['project'] or template['tenant'] != config['tenant']
            or DIRECTORY + '#' + operation not in config['capabilities']
            or set(template.get('operations', ())) not in (
                set(original_operations), {*original_operations, operation}
            )
        ):
            raise PermissionError('ORIGINAL_DIRECTORY_READ_AUTHORITY_REQUIRED')
        if operation not in template['operations']:
            template['operations'].append(operation)
    candidate['manifest_sha'] = authority_manifest(
        candidate['capabilities'], candidate['workspace_scopes'],
        binding_digest(candidate['workspace_bindings'], runtime, principals),
    )
    return candidate


def prepare_directory_authority(config, runtime, principals, *, include_finance=False):
    """Build the candidate plan only after checking the original authorization pin."""
    original_binding = binding_digest(config['workspace_bindings'], runtime, principals)
    if config['manifest_sha'] != authority_manifest(
        config['capabilities'], config['workspace_scopes'], original_binding
    ):
        raise ValueError('ORIGINAL_COMMUNITY_AUTHORITY_PIN_CHANGED')

    candidate = deepcopy(config)
    directory_scope = DIRECTORY + '#platform_community_directory'
    existing = candidate['workspace_bindings'].get(directory_scope)
    if existing and existing['role'] == 'PLATFORM_OWNER' and set(existing.get('operations', ())) == {'list', 'status'}:
        if directory_scope not in candidate['workspace_scopes']:
            raise ValueError('COMMUNITY_DIRECTORY_SCOPE_ALREADY_CONFIGURED')
        existing['operations'] = list(DIRECTORY_SCOPES['platform_community_directory'][1])
    if include_finance:
        finance_scope = DIRECTORY + '#platform_community_finance'
        finance = candidate['workspace_bindings'].get(finance_scope)
        operations = FINANCE_SCOPES['platform_community_finance'][1]
        if (finance and finance['role'] == 'PLATFORM_OWNER'
                and set(finance.get('operations', ())) == set(operations) - {'community_orders'}):
            if finance_scope not in candidate['workspace_scopes']:
                raise ValueError('COMMUNITY_DIRECTORY_SCOPE_ALREADY_CONFIGURED')
            finance['operations'] = list(operations)
    for operation in PLATFORM_WRITES:
        capability = DIRECTORY + '#' + operation
        if capability not in candidate['capabilities']:
            candidate['capabilities'].append(capability)
    desired_scopes = {**DIRECTORY_SCOPES, **FINANCE_SCOPES} if include_finance else DIRECTORY_SCOPES
    for name, (role, operations) in desired_scopes.items():
        scope = DIRECTORY + '#' + name
        if any(DIRECTORY + '#' + operation not in candidate['capabilities'] for operation in operations):
            raise PermissionError('ORIGINAL_DIRECTORY_CAPABILITY_REQUIRED')
        template = {
            'project': config['project'],
            'tenant': config['tenant'],
            'role': role,
            'operations': list(operations),
        }
        if scope in candidate['workspace_scopes'] or scope in candidate['workspace_bindings']:
            if scope not in candidate['workspace_scopes'] or candidate['workspace_bindings'].get(scope) != template:
                raise ValueError('COMMUNITY_DIRECTORY_SCOPE_ALREADY_CONFIGURED')
            continue
        candidate['workspace_scopes'].append(scope)
        candidate['workspace_bindings'][scope] = template

    new_binding = binding_digest(candidate['workspace_bindings'], runtime, principals)
    candidate['manifest_sha'] = authority_manifest(
        candidate['capabilities'], candidate['workspace_scopes'], new_binding
    )
    return candidate


def directory_session_workspaces(center, admin):
    """Advertise configured directory scopes from the already validated session."""
    if admin is None:
        return []

    from scripts.community_admin_route_gate import template_digest

    templates = getattr(center, 'community_admin_workspace_bindings', {})
    pins = getattr(center, 'community_admin_template_pins', {})
    workspaces = []
    for name, (role, operations) in {**DIRECTORY_SCOPES, **FINANCE_SCOPES}.items():
        scope = DIRECTORY + '#' + name
        if scope not in admin['workspace_scopes']:
            continue
        template = templates.get(scope)
        allowed_operations = [set(operations)]
        if name in EXISTING_READ_BINDINGS:
            allowed_operations.append({*operations, EXISTING_READ_BINDINGS[name]})
        if (
            not template or pins.get(scope) != template_digest(template)
            or template['project'] != admin['project'] or template['tenant'] != admin['tenant']
            or template['role'] != role or set(template.get('operations', ())) not in allowed_operations
            or not any(DIRECTORY + '#' + operation in admin['capabilities'] for operation in operations)
        ):
            continue
        workspaces.append({'kind': 'COMMUNITY', 'workspace': name, 'role': role})
    return workspaces


def wire_directory_session_source(source):
    """Connect the catalog after the original session validates administrator authority."""
    anchor = "            showcase=getattr(self.operations,'platform_showcase',None)"
    if source.count(anchor) != 1 or 'directory_session_workspaces' in source:
        raise ValueError('ORIGINAL_SESSION_COMPOSITION_CHANGED')
    return source.replace(anchor, (
        '            from scripts.community_directory_authority_plan import directory_session_workspaces\n'
        '            registered = {entry["workspace"] for entry in workspaces if entry["kind"] == "COMMUNITY"}\n'
        '            workspaces.extend(entry for entry in directory_session_workspaces(self.center, admin)\n'
        '                              if entry["workspace"] not in registered)\n'
        + anchor
    ), 1)


def wire_directory_route_inventory(original):
    """Register the two new operations on the verified original route inventory."""
    from hashlib import sha256

    if sha256(original).hexdigest() != ROUTE_INVENTORY_PIN:
        raise ValueError('ORIGINAL_DIRECTORY_ROUTE_INVENTORY_CHANGED')
    source=original.decode('utf-8')
    anchor=" '/community/directory': ('community_earnings',"
    if source.count(anchor)!=1 or any(repr(operation) in source for operation in PLATFORM_WRITES):
        raise ValueError('ORIGINAL_DIRECTORY_ROUTE_INVENTORY_CHANGED')
    new_operations=''.join('\n                          '+repr(operation)+',' for operation in PLATFORM_WRITES)
    return source.replace(anchor,anchor+new_operations,1).encode('utf-8')


def prepare_host_directory_plan(host, plan, principals, expected_root_uid):
    """Stage a companion plan using only the original locked host's runtime."""
    if not expected_root_uid or host.center is None or host.center_lock is None:
        raise PermissionError('ORIGINAL_LOCKED_COMMUNITY_HOST_REQUIRED')
    if host.plan != plan or host.application.server is not None:
        raise PermissionError('ORIGINAL_OFFLINE_COMMUNITY_HOST_REQUIRED')

    # The caller supplies the original host configuration's Principals.
    if type(principals) is not dict:
        raise ValueError('ORIGINAL_COMMUNITY_PRINCIPALS_REQUIRED')

    config = plan['community_admin_authority']
    current = host.center.community_admin_authority
    if current.manifest_sha != config['manifest_sha'] or current.authority(expected_root_uid)['kind'] != 'ROOT':
        raise PermissionError('EXPECTED_COMMUNITY_ROOT_REQUIRED')
    candidate = deepcopy(plan)
    candidate['community_admin_authority'] = prepare_directory_authority(
        config, host.persistence.runtime, principals,
        include_finance=DIRECTORY+'#platform_community_finance' in config['workspace_scopes'],
    )
    return candidate


def migrate_directory_authority(center, config, candidate, runtime, principals, root_uid, *, include_finance=False,
                                existing_reads_only=False, rollback_existing_reads=False):
    """Reissue current grants in one transaction under the original authority rules."""
    if rollback_existing_reads:
        if not existing_reads_only or config != prepare_existing_read_bindings(candidate, runtime, principals):
            raise ValueError('DIRECTORY_ROLLBACK_DOES_NOT_MATCH_ORIGINAL_PLAN')
    elif candidate != (prepare_existing_read_bindings(config, runtime, principals) if existing_reads_only
                       else prepare_directory_authority(config, runtime, principals, include_finance=include_finance)):
        raise ValueError('DIRECTORY_CANDIDATE_DOES_NOT_MATCH_ORIGINAL_PLAN')
    if candidate == config:
        return 0

    def authority(plan):
        return CommunityAdminAuthority(
            center, plan['project'], plan['tenant'], tuple(plan['capabilities']),
            tuple(plan['workspace_scopes']),
            binding_digest(plan['workspace_bindings'], runtime, principals),
        )

    old = authority(config)
    new = authority(candidate)
    with center.tx():
        rows = center.db.execute(
            'SELECT subject_idx FROM links WHERE channel=? AND project=? AND active=1',
            (CHANNEL, old.project),
        ).fetchall()
        records = [old.authority(row[0]) for row in rows]
        if [record['uid'] for record in records if record['kind'] == 'ROOT'] != [root_uid]:
            raise PermissionError('EXPECTED_COMMUNITY_ROOT_REQUIRED')
        for record in records:
            updated = dict(record, manifest_sha=new.manifest_sha, scope_binding_sha=new.scope_binding_sha)
            if record['kind'] == 'ROOT' and not existing_reads_only:
                updated['workspace_scopes'] = sorted(new.workspace_scopes)
                new_platform_writes={DIRECTORY+'#'+operation for operation in PLATFORM_WRITES}
                updated['capabilities'] = sorted(set(record['capabilities'])|new_platform_writes)
            new._write(updated, True)
        for record in records:
            new.authority(record['uid'])
        event = ('COMMUNITY_DIRECTORY_AUTHORITY_RESTORED' if rollback_existing_reads
                 else 'COMMUNITY_DIRECTORY_AUTHORITY_MIGRATED')
        center.audit(new.project, root_uid, event, new.manifest_sha)
    return len(records)
