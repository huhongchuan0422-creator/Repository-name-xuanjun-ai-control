"""Forward the platform's authenticated mall setting requests to the F service."""

import json
import os
import socket
import stat
import struct


OPERATIONS = {
    'mall_customers': {'after_id'},
    'mall_orders': {'after_id', 'status'},
    'mall_merchants': {'after_workspace'},
    'mall_overview': set(),
    'mall_refunds': {'after_id'},
    'mall_refund_approve': {'application_id','expected_revision'},
    'mall_refund_query': {'application_id'},
    'mall_refund_reject': {'application_id', 'expected_revision', 'opinion'},
    'mall_return_approve': {'application_id', 'expected_revision', 'return_instructions'},
    'mall_return_receive': {'application_id', 'expected_revision'},
    'mall_payee_options': set(),
    'mall_payee_read': {'scene'},
    'mall_payee_save': {'scene', 'expected_revision', 'merchant_locator',
                       'sub_mchid', 'payee_name'},
}
MAX_REQUEST = 4096
MAX_RESPONSE = 65536


def _read(connection, limit):
    with connection.makefile('rb') as stream:
        data = stream.readline(limit + 1)
    if len(data) > limit or not data.endswith(b'\n'):
        raise ValueError('INVALID_MALL_SETTINGS_MESSAGE')
    value = json.loads(data)
    if type(value) is not dict:
        raise ValueError('INVALID_MALL_SETTINGS_MESSAGE')
    return value


def _send(connection, value, limit):
    data = json.dumps(value, ensure_ascii=False, separators=(',', ':')).encode('utf-8') + b'\n'
    if len(data) > limit:
        raise ValueError('INVALID_MALL_SETTINGS_MESSAGE')
    connection.sendall(data)


def _validate_operation(operation, params, scene):
    if (type(operation) is not str or operation not in OPERATIONS or type(params) is not dict
            or set(params) != OPERATIONS[operation]
            or ('scene' in params and params['scene'] != scene)):
        raise ValueError('INVALID_PLATFORM_MALL_SETTINGS_REQUEST')


def _matches_portal_realm(portal, project, tenant, *, read_only):
    """Trust only the service-configured portal and the exact F destination."""
    source = (portal.get('project'), portal.get('tenant'))
    target = (project, tenant)
    if not all(isinstance(value, str) and value for value in source + target):
        return False
    setting = 'F_MALL_READ_REALMS' if read_only else 'F_MALL_REFUND_REALMS'
    configured = os.environ.get(setting)
    if configured is None:
        return source == target
    try:
        pair = json.loads(configured)
    except ValueError:
        return False
    return pair == {'portal': list(source), 'mall': list(target)}


def resolve_mall_grant(binding, actor, f_owners, *, portal=None, read_only=False):
    """Use the original system-owned F realm for an explicitly mapped portal root."""
    owner = f_owners.get(actor) if portal is None else 'system_community_platform'
    if owner != 'system_community_platform':
        return None
    identity = binding.application.identity
    scene = binding.settings_scene
    registered = identity.scenes.get(scene)
    if registered is None:
        return None
    project = registered['project']
    scope = identity.runtime.bindings.get(registered['principal'])
    if scope is None or not binding.application.commerce.is_platform_mall(project, scope):
        return None
    if portal is not None:
        if (scene != 'f-love-mall' or portal.get('kind') != 'ROOT'
                or portal.get('uid') != actor or actor == owner
                or not _matches_portal_realm(portal, project, scope['tenant_id'], read_only=read_only)
                or type(portal.get('revision')) is not int or portal['revision'] < 1):
            return None
    center = identity.center
    row = center.db.execute('SELECT * FROM projects WHERE id=? AND active=1', (project,)).fetchone()
    if row is None or row['owner'] != owner or row['tenant'] != scope['tenant_id']:
        return None
    document = json.loads(center.decrypt(row['payload'], 'project:' + project))
    if (document.get('kind') != 'COMMUNITY_PLATFORM_REALM'
            or document.get('source') != 'OWNER_APPROVED_FIRST_INSTALL'
            or document.get('authority_ref') != row['authority_ref'] or document.get('requirements') != []):
        return None
    if portal is not None:
        return dict(role='PLATFORM_OWNER', project=project, scope=scope, tenant=row['tenant'],
                    user_id=actor, portal_actor=actor, portal_revision=portal['revision'])
    return {'role': 'PLATFORM_OWNER', 'project': project, 'scope': scope,
            'user_id': owner, 'portal_actor': actor}



def _mall_customers(binding, grant, params):
    after_id = params['after_id']
    if (type(after_id) is not str or len(after_id) > 64
            or any(not (c.isascii() and (c.isalnum() or c in '_-')) for c in after_id)):
        raise ValueError('INVALID_PLATFORM_MALL_CUSTOMER_CURSOR')
    if grant['scope']['tenant_id'] != grant['tenant']:
        raise PermissionError('PLATFORM_MALL_CUSTOMER_SCOPE_DENIED')
    center = binding.application.identity.center
    project = grant['project']
    rows = center.db.execute(
        "SELECT DISTINCT user_id FROM links "
        "WHERE channel='WECHAT_MINI' AND active=1 AND project=? AND user_id>? "
        "ORDER BY user_id LIMIT 51",
        (project, after_id),
    ).fetchall()
    records = []
    for (uid,) in rows[:50]:
        profile_key = center.idx('community-profile:' + project + ':' + uid)
        profile = center.db.execute(
            "SELECT payload FROM links WHERE channel='COMMUNITY_CUSTOMER_PROFILE' "
            "AND project=? AND user_id=? AND subject_idx=? AND active=1",
            (project, uid, profile_key),
        ).fetchone()
        profile_data = json.loads(center.decrypt(profile[0], 'COMMUNITY_CUSTOMER_PROFILE:' + profile_key)) if profile else {}
        records.append(dict(
            user_id=uid, nickname=profile_data.get('nickname', ''), user_type='CUSTOMER',
            active=True, verified=True, profile_edit_allowed=False,
            consumption_minor=None, points_balance=None, owned_order_count=None,
        ))
    return dict(records=records, has_more=len(rows)>50,
                next_cursor=rows[49][0] if len(rows)>50 else None)


def _mall_orders(binding, grant, params):
    after_id = params['after_id']
    status = params['status']
    if (type(after_id) is not int or not 0 <= after_id <= 9223372036854775807
            or status not in ('ALL', 'PENDING', 'SUCCESS', 'FAILED', 'CANCELLED', 'REFUNDED')):
        raise ValueError('INVALID_PLATFORM_MALL_ORDER_PAGE')
    scope = grant['scope']
    if scope['tenant_id'] != grant['tenant']:
        raise PermissionError('PLATFORM_MALL_ORDER_SCOPE_DENIED')
    args = (scope['tenant_id'], scope['merchant_id'], scope['store_id'], after_id)
    query = ('SELECT rowid,reference,amount_minor,currency,state FROM orders '
             'WHERE tenant_id=? AND merchant_id=? AND store_id=? AND rowid>?')
    if status != 'ALL':
        query += ' AND state=?'
        args += (status,)
    db = binding.application.identity.runtime.demo.db
    rows = db.execute(query + ' ORDER BY rowid LIMIT 51', args).fetchall()
    return {
        'records': [
            dict(id=row[0], reference=row[1], amount_minor=row[2], currency=row[3], order_state=row[4])
            for row in rows[:50]
        ],
        'has_more': len(rows) > 50,
        'next_cursor': rows[49][0] if len(rows) > 50 else None,
    }


def _mall_merchant_targets(binding, grant):
    from types import SimpleNamespace
    import re
    from scripts.community_platform_merchants import PlatformMerchants, merchant_key
    if grant['scope']['tenant_id'] != grant['tenant']:
        raise PermissionError('PLATFORM_MALL_MERCHANT_SCOPE_DENIED')

    app = binding.application
    class NativeMerchantReader(PlatformMerchants):
        def _native_targets(self, grant, static_targets):
            service = self.operations.onboarding
            if service is None or service.wechat_applyment is None:
                return {}
            from scripts.native_lifecycle import read_opened
            registered_scopes = {merchant_key(target['scope']) for target in static_targets.values()}
            rows = self.center.db.execute(
                """SELECT project,user_id,subject_idx,payload FROM links
                   WHERE channel='COMMUNITY_MERCHANT_OPENING' AND active=1"""
            ).fetchall()
            targets = {}
            for application, owner, key, payload in rows:
                try:
                    opening = service._decode(payload,'community-opening:'+key+':'+application)
                    if (opening.get('provenance') != 'WECHAT_FINISHED_NATIVE_STORE_V1'
                            or opening.get('state') != 'OPENED'
                            or opening.get('project') != grant['project']
                            or opening.get('origin_tenant') != grant['tenant']):
                        continue
                    verified = read_opened(service,self.operations,application,owner)
                except (PermissionError, ValueError):
                    continue
                if not verified or verified.get('project') != grant['project']:
                    continue
                name, scope = verified['workspace'], verified['scope']
                if (not re.fullmatch(r'wxw_[0-9a-f]{48}',name) or merchant_key(scope) != key
                        or name in static_targets or name in targets or key in registered_scopes):
                    continue
                targets[name] = {'scope':scope,'user_id':owner}
                registered_scopes.add(key)
            return targets

    merchants = NativeMerchantReader(SimpleNamespace(
        center=app.center, commerce=SimpleNamespace(operations=app.operations),
    ))
    unavailable = []
    targets = merchants._targets(grant, unavailable)
    targets.update(merchants._native_targets(grant, targets))
    return merchants, targets, unavailable


def platform_overview(binding, grant, targets, unavailable):
    from scripts.community_financial_views import verified_refund_total
    from scripts.community_order_provider_projection import provider_evidence

    if grant['scope']['tenant_id'] != grant['tenant']:
        raise PermissionError('PLATFORM_MALL_OVERVIEW_SCOPE_DENIED')

    scopes = {tuple(grant['scope'][key] for key in ('tenant_id', 'merchant_id', 'store_id'))}
    for target in targets.values():
        scope = target['scope']
        if scope['tenant_id'] != grant['tenant']:
            raise PermissionError('PLATFORM_MALL_OVERVIEW_SCOPE_DENIED')
        scopes.add((scope['tenant_id'], scope['merchant_id'], scope['store_id']))

    app = binding.application
    db = app.operations.runtime.demo.db
    order_counts = {}
    paid_count = gross = refunds = unverified = 0
    for tenant, merchant, store in sorted(scopes):
        identity = dict(tenant_id=tenant, merchant_id=merchant, store_id=store)
        rows = db.execute(
            'SELECT reference,amount_minor,currency,state FROM orders '
            'WHERE tenant_id=? AND merchant_id=? AND store_id=?',
            (tenant, merchant, store),
        )
        for reference, amount, currency, status in rows:
            order_counts[status] = order_counts.get(status, 0) + 1
            if status not in ('SUCCESS', 'REFUNDED'):
                continue
            if currency != 'CNY' or provider_evidence(db, identity, reference) is None:
                unverified += 1
                continue
            refunded = verified_refund_total(db, identity, reference)
            if refunded > amount:
                raise ValueError('REFUND_TOTAL_EXCEEDS_PAYMENT')
            paid_count += 1
            gross += amount
            refunds += refunded

    user_count, = app.center.db.execute(
        "SELECT COUNT(DISTINCT user_id) FROM links WHERE project=? AND channel='WECHAT_MINI' AND active=1",
        (grant['project'],),
    ).fetchone()
    return dict(
        admitted_store_count=len(scopes), project_user_count=user_count, order_counts=order_counts,
        signed_paid_order_count=paid_count, signed_gross_payment_minor=gross,
        signed_refund_minor=refunds, signed_net_payment_minor=gross-refunds,
        unverified_paid_state_count=unverified, currency='CNY',
        amount_basis='GROSS_ORIGINAL_PAYMENTS_BEFORE_REFUNDS', finance_status='UNCONFIRMED',
        coverage='ORIGINAL_PROJECT_ADMITTED_STORES', coverage_complete=not unavailable,
        unavailable_mapping_count=len(unavailable), unavailable_mappings=unavailable[:50],
        unavailable_mappings_truncated=len(unavailable)>50,
        totals_scope='ACCESSIBLE_STORE_SUBTOTAL' if unavailable else 'ALL_CURRENT_ADMITTED_STORES',
    )


def _mall_overview(binding, grant, params):
    _, targets, unavailable = _mall_merchant_targets(binding, grant)
    return platform_overview(binding, grant, targets, unavailable)


def _mall_merchants(binding, grant, params):
    cursor = params['after_workspace']
    if type(cursor) is not str or len(cursor) > 64:
        raise ValueError('INVALID_MERCHANT_CURSOR')
    merchants, targets, unavailable = _mall_merchant_targets(binding, grant)
    names = [name for name in sorted(targets) if name > cursor][:51]
    runtime = merchants.operations.runtime.demo
    records = []
    for name in names[:50]:
        scope = targets[name]['scope']
        key = tuple(scope[field] for field in ('tenant_id', 'merchant_id', 'store_id'))
        profile = runtime.merchant_db.execute(
            'SELECT name,status FROM merchant_profiles '
            'WHERE tenant_id=? AND merchant_id=? AND store_id=?', key,
        ).fetchone()
        counts = dict(runtime.db.execute(
            'SELECT state,COUNT(*) FROM orders WHERE tenant_id=? AND merchant_id=? '
            'AND store_id=? GROUP BY state', key,
        ))
        records.append({
            'workspace': name, 'scope': scope,
            'name': profile[0] if profile else '',
            'store_status': profile[1] if profile else 'NOT_CREATED',
            'lifecycle': merchants._read(grant, scope),
            'order_counts': counts, 'finance_status': 'UNCONFIRMED',
        })
    return {
        'records': records, 'has_more': len(names) > 50,
        'next_cursor': names[49] if len(names) > 50 else None,
        'coverage': 'ORIGINAL_PROJECT_ADMITTED_MERCHANTS',
        'coverage_complete': not unavailable,
        'unavailable_mapping_count': len(unavailable),
    }


def _mall_refunds(binding, resolve_grant, actor, operation, params):
    from types import SimpleNamespace
    from scripts.community_refund_requests import RefundRequests

    app = binding.application
    actions = getattr(app.commerce, 'mall_refund_actions', None)
    if actions is None:
        raise PermissionError('PLATFORM_MALL_PROVIDER_ACTIONS_UNAVAILABLE')

    def authorize():
        grant = resolve_grant(actor)
        if (grant is None or grant.get('portal_actor') != actor or grant.get('user_id') != actor
                or grant.get('role') != 'PLATFORM_OWNER' or not grant.get('portal_revision')):
            raise PermissionError('PLATFORM_MALL_REFUND_APPROVER_REQUIRED')
        policy = actions.mall_refund_policy(grant)
        if grant['scope']['tenant_id'] != grant['tenant']:
            raise PermissionError('PLATFORM_MALL_REFUND_GRANT_REQUIRED')
        if operation not in ('mall_refunds', 'mall_refund_reject', 'mall_return_approve') and (
                policy is None or 'REFUND' not in policy['enabled_operations']):
            raise PermissionError('PLATFORM_MALL_REFUND_GRANT_REQUIRED')
        return grant, policy

    grant, policy = authorize()
    refunds = RefundRequests(app.commerce)
    if operation == 'mall_refunds':
        page = refunds.directory(grant, params)
        return dict(page, refund_enabled=bool(policy and 'REFUND' in policy['enabled_operations']),
                    records=[dict({key: record[key] for key in
            ('application_id','reference','amount_minor','reason','status','revision')},
            opinion=record.get('opinion', '') if record['status'] == 'REJECTED' else '',
            return_required=refunds.platform_return_required(grant, record),
            return_instructions=record.get('return_instructions', ''))
            for record in page['records']])
    application = params['application_id']
    record = refunds.review(grant, 'refund_application_read', {'application_id':application})
    if operation == 'mall_refund_reject':
        opinion = params['opinion']
        if not isinstance(opinion, str) or not 1 <= len(opinion.strip()) <= 300:
            raise ValueError('INVALID_REFUND_REJECTION_REASON')
        result = refunds.review(grant, 'refund_decide', dict(
            application_id=application, expected_revision=params['expected_revision'],
            decision='REJECTED', opinion=opinion.strip()))
        return {key: result[key] for key in ('application_id', 'status', 'revision')}
    if operation == 'mall_return_approve':
        result = refunds.review(grant, operation, params)
        return {key: result[key] for key in ('application_id', 'status', 'revision', 'return_instructions')}
    actions._order_policy(grant, policy, record['reference'], 'REFUND')
    if operation == 'mall_return_receive':
        refunds.review(grant, operation, params)
    if operation == 'mall_refund_approve' and record['status']=='SUBMITTED':
        if type(params['expected_revision']) is not int or params['expected_revision']<1:
            raise ValueError('INVALID_REFUND_REVIEW_VERSION')
        refunds.review(grant, 'refund_decide', dict(application_id=application,
            expected_revision=params['expected_revision'],decision='APPROVED',opinion='平台同意退款'))

    def provider_dispatch(session, csrf, body):
        if body['operation'] not in ('refund','query_refund','status_refund'):
            raise PermissionError('PLATFORM_MALL_REFUND_OPERATION_REQUIRED')
        return actions._dispatch(session, csrf, body, authorize=authorize)

    proxy = SimpleNamespace(_authorize=lambda *_:authorize(), dispatch=provider_dispatch)
    execute = 'execute_refund_application' if operation in ('mall_refund_approve', 'mall_return_receive') else 'query_refund_application'
    try:
        result = refunds.execute(proxy, None, None, binding.settings_scene, execute, {'application_id':application})
    except ValueError as error:
        if (operation == 'mall_refund_query' and record['status'] == 'EXECUTION_RESERVED'
                and str(error) == 'PROVIDER_ACTION_NOT_FOUND'):
            return dict(application_id=application, status='RESUME_REQUIRED')
        raise
    return {key:result[key] for key in ('application_id','status','amount_minor') if key in result}

def send_mall_settings(path, root_account, operation, params, *, scene):
    """The portal calls this only after verifying the session and CSRF."""
    if not root_account or root_account.get('kind') != 'ROOT':
        raise PermissionError('PLATFORM_MALL_SETTINGS_ROOT_REQUIRED')
    refund = operation.startswith(('mall_refund', 'mall_return'))
    scoped_read = operation in ('mall_orders', 'mall_customers', 'mall_merchants', 'mall_overview') or (operation in ('mall_payee_options', 'mall_payee_read') and 'uid' in root_account)
    actor = root_account.get('uid' if refund or scoped_read else 'user_id')
    if not isinstance(actor, str) or not 1 <= len(actor) <= 128:
        raise PermissionError('PLATFORM_MALL_SETTINGS_ROOT_REQUIRED')
    _validate_operation(operation, params, scene)
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
            connection.settimeout(24 if operation.startswith(('mall_refund', 'mall_return')) else 5)
            connection.connect(path)
            message = {'actor': actor, 'operation': operation, 'params': params}
            if refund or scoped_read:
                message['portal'] = {k: root_account[k] for k in ('uid','kind','project','tenant','revision')}
            _send(connection, message, MAX_REQUEST)
            response = _read(connection, MAX_RESPONSE)
    except OSError as error:
        raise RuntimeError('PLATFORM_MALL_SETTINGS_UNAVAILABLE') from error
    if set(response) == {'result'} and isinstance(response['result'], dict):
        return response['result']
    if response == {'error': 'MALL_PAYEE_SETTINGS_VERSION_CONFLICT'}:
        raise ValueError('MALL_PAYEE_SETTINGS_VERSION_CONFLICT')
    if response == {'error': 'PLATFORM_MALL_SETTINGS_DENIED'}:
        raise PermissionError('PLATFORM_MALL_SETTINGS_DENIED')
    raise RuntimeError('PLATFORM_MALL_SETTINGS_UNAVAILABLE')


def serve_mall_settings(connection, *, portal_uid, resolve_grant, binding, scene):
    """Resolve the verified portal actor to its original F platform grant."""
    if type(portal_uid) is not int or portal_uid <= 0:
        raise ValueError('INVALID_PLATFORM_MALL_SETTINGS_PEER')
    connection.settimeout(0.5)
    credentials = connection.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize('3i'))
    _, uid, _ = struct.unpack('3i', credentials)
    try:
        if uid != portal_uid:
            raise PermissionError('PLATFORM_MALL_SETTINGS_PEER_DENIED')
        request = _read(connection, MAX_REQUEST)
        if not {'actor', 'operation', 'params'} <= set(request):
            raise ValueError('INVALID_PLATFORM_MALL_SETTINGS_REQUEST')
        actor, operation, params = (request[key] for key in ('actor', 'operation', 'params'))
        if not isinstance(actor, str) or not 1 <= len(actor) <= 128:
            raise PermissionError('PLATFORM_MALL_SETTINGS_ACTOR_DENIED')
        _validate_operation(operation, params, scene)
        scoped_read = operation in ('mall_orders', 'mall_customers', 'mall_merchants', 'mall_overview') or (operation in ('mall_payee_options','mall_payee_read') and 'portal' in request)
        if operation.startswith(('mall_refund','mall_return')) or scoped_read:
            portal = request.get('portal')
            if type(portal) is not dict or set(request) != {'actor','operation','params','portal'}:
                raise PermissionError('PLATFORM_MALL_SETTINGS_ACTOR_DENIED')
            # Only the authenticated portal peer may supply the server-resolved role.
            resolve_grant = lambda uid: resolve_mall_grant(binding, uid, {}, portal=portal,
                                                          read_only=operation in ('mall_orders', 'mall_customers', 'mall_merchants', 'mall_overview'))
        elif set(request) != {'actor','operation','params'}:
            raise ValueError('INVALID_PLATFORM_MALL_SETTINGS_REQUEST')
        grant = resolve_grant(actor)
        if grant is None or grant.get('role') != 'PLATFORM_OWNER':
            raise PermissionError('PLATFORM_MALL_SETTINGS_ACTOR_DENIED')
        if operation == 'mall_customers':
            result = _mall_customers(binding, grant, params)
        elif operation == 'mall_merchants':
            result = _mall_merchants(binding, grant, params)
        elif operation == 'mall_overview':
            result = _mall_overview(binding, grant, params)
        elif operation == 'mall_orders':
            result = _mall_orders(binding, grant, params)
        else:
            result = (_mall_refunds(binding, resolve_grant, actor, operation, params)
                  if operation in ('mall_refunds','mall_refund_approve','mall_refund_query',
                                   'mall_return_approve','mall_return_receive','mall_refund_reject')
                  else binding.settings(grant, operation, params))
        response = {'result': result}
    except PermissionError:
        response = {'error': 'PLATFORM_MALL_SETTINGS_DENIED'}
    except ValueError as error:
        response = {'error': (
            'MALL_PAYEE_SETTINGS_VERSION_CONFLICT'
            if str(error) == 'MALL_PAYEE_SETTINGS_VERSION_CONFLICT'
            else 'INVALID_PLATFORM_MALL_SETTINGS_REQUEST'
        )}
    except RuntimeError:
        response = {'error': 'PLATFORM_MALL_SETTINGS_UNAVAILABLE'}
    _send(connection, response, MAX_RESPONSE)


def attach_settings_listener(server, listener, *, portal_uid, binding, f_owners):
    """Poll the local listener on the F server's own thread and Center connection."""
    if listener.family != socket.AF_UNIX or not listener.getsockopt(socket.SOL_SOCKET, socket.SO_ACCEPTCONN):
        raise ValueError('LISTENING_UNIX_MALL_SETTINGS_SOCKET_REQUIRED')
    if not f_owners or any(type(key) is not str or type(value) is not str or not key or not value
                           for key, value in f_owners.items()):
        raise ValueError('EXACT_PORTAL_TO_F_OWNER_MAPPING_REQUIRED')
    f_owners = dict(f_owners)
    listener.setblocking(False)
    original_service_actions = server.service_actions
    original_close = server.server_close

    def service_actions():
        original_service_actions()
        try:
            connection, _ = listener.accept()
        except BlockingIOError:
            return
        with connection:
            try:
                serve_mall_settings(
                    connection, portal_uid=portal_uid,
                    resolve_grant=lambda actor: resolve_mall_grant(binding, actor, f_owners),
                    binding=binding, scene=binding.settings_scene,
                )
            except (OSError, ValueError):
                # A caller disconnecting must not interrupt the mini-program server.
                return

    def server_close():
        try:
            listener.close()
        finally:
            original_close()

    server.service_actions = service_actions
    server.server_close = server_close


def open_settings_listener(path, group):
    """Bind within a service-owned directory provisioned by the release."""
    if not os.path.isabs(path) or type(group) is not int or group <= 0:
        raise ValueError('EXACT_MALL_SETTINGS_SOCKET_AND_GROUP_REQUIRED')
    parent = os.stat(os.path.dirname(path), follow_symlinks=False)
    if not stat.S_ISDIR(parent.st_mode) or parent.st_uid != os.getuid() or parent.st_mode & 0o022:
        raise PermissionError('PROTECTED_MALL_SETTINGS_SOCKET_DIRECTORY_REQUIRED')
    try:
        previous = os.stat(path, follow_symlinks=False)
    except FileNotFoundError:
        previous = None
    if previous is not None:
        if not stat.S_ISSOCK(previous.st_mode) or previous.st_uid != os.getuid():
            raise PermissionError('MALL_SETTINGS_SOCKET_PATH_OCCUPIED')
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as existing:
            existing.settimeout(0.1)
            try:
                existing.connect(path)
            except ConnectionRefusedError:
                os.unlink(path)
            else:
                raise OSError('MALL_SETTINGS_SOCKET_ALREADY_ACTIVE')
    listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    bound = False
    try:
        listener.bind(path)
        bound = True
        os.chown(path, -1, group)
        os.chmod(path, 0o660)
        listener.listen(8)
    except BaseException:
        listener.close()
        if bound:
            os.unlink(path)
        raise
    return listener