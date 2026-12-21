"""Honor the original, unrevoked internal platform registration."""

import json

from cryptography.exceptions import InvalidTag


def project_available(center, project, tenant):
    if project is None or project['active'] != 1 or project['tenant'] != tenant:
        return False
    if project['expires'] > center.now():
        return True
    if project['owner'] != 'system_community_platform' or project['revision'] != 1:
        return False
    original = center.db.execute(
        'SELECT payload FROM project_history WHERE project=? AND revision=1',
        (project['id'],),
    ).fetchone()
    if original is None or original[0] != project['payload']:
        return False
    try:
        payload = json.loads(center.decrypt(project['payload'], 'project:' + project['id']))
    except (InvalidTag, TypeError, ValueError):
        return False
    return (
        isinstance(payload, dict)
        and set(payload) == {'kind', 'source', 'title', 'requirements', 'authority_ref'}
        and payload['kind'] == 'COMMUNITY_PLATFORM_REALM'
        and payload['source'] == 'OWNER_APPROVED_FIRST_INSTALL'
        and payload['requirements'] == []
        and bool(project['authority_ref'])
        and payload['authority_ref'] == project['authority_ref']
    )

