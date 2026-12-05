"""Loopback-only TEST_ONLY task-center web application.

The API rebuilds every projection from the canonical Supervisor SQLite file.
It exposes no mutation endpoint and cannot dispatch production work.
"""
from __future__ import print_function

import argparse
import hashlib
import json
import os
import signal
import socket
import sqlite3
import sys
import threading
import time
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlsplit

sys.path.insert(0, os.path.dirname(__file__))
from reusable_task_gateway import (GatewayKernel, TestOnlyExecutor,
                                   TestTenantAuthority, canonical)
from model_orchestration import ModelControl, ModelScheduler, load_master_key
from task_supervisor import Supervisor
from task_writer_fence import Fence
from execution_policy_gateway import ExecutionPolicyGateway
from connection_management import ConnectionManager
from codex_execution_adapter import (CodexExecutionControl,
                                     CodexAppServerTransport)
from task_center_session_auth import FileTestIdentityProvider, SessionStore
from secure_file_input import read_owned_secret_file
from provider_onboarding import (ensure_schema as ensure_onboarding_schema,
                                 public_presets, projection as onboarding_projection,
                                 saved_credential, test_connection, test_model,
                                 issue_receipt, save as save_onboarding)
from task_center_mcp import RemoteTaskCenterMCP
from task_center_mcp_dispatch_host import (WRITE_TOOLS, dispatch_rpc,
    validate_config as validate_dispatch_config, load_config as load_dispatch_config,
    check_existing_bindings)
from task_center_mcp_auth import MCPAuthorizationStore
from task_center_mcp_service import (MCPModelWorkerLoop,MCPServiceLease,
                                     MCPTaskService,
                                     ensure_schema as ensure_mcp_task_schema,
                                     recover_incomplete_mcp_starts)
from digital_twin_projection import build_projection as build_twin_projection
from unified_admin_projection import build_projection as build_admin_projection


ROOT = os.path.realpath(os.path.join(os.path.dirname(__file__), '..'))
MCP_BODY_READ_TIMEOUT_SECONDS = 2


class TaskCenterHTTPServer(HTTPServer):
    """HTTP listener whose close also releases the MCP ledger lease."""
    def service_actions(self):
        observer=getattr(self,"correction_observer",None)
        if observer is not None:
            try:observer.tick()
            except Exception:
                observer.last_report=None
                observer.status={'state':'HOLD_OBSERVATION_FAILED','dispatch_performed':False,'business_mutation':False}

    def server_close(self):
        try:
            HTTPServer.server_close(self)
        finally:
            lease=getattr(self,'mcp_service_lease',None)
            if lease is not None:
                self.mcp_service_lease=None
                lease.close()


ASSET_ROOT = os.path.join(ROOT, 'demos', 'task-center-digital-twin')
WORKBENCH_ROOT = os.path.join(ROOT, 'demos', 'owner-workbench-v2')
ASSETS = {
    '/': ('index.html', 'text/html; charset=utf-8'),
    '/index.html': ('index.html', 'text/html; charset=utf-8'),
    '/app.js': ('app.js', 'application/javascript; charset=utf-8'),
    '/styles.css': ('styles.css', 'text/css; charset=utf-8'),
    '/admin.html': ('admin.html', 'text/html; charset=utf-8'),
    '/admin.js': ('admin.js', 'application/javascript; charset=utf-8'),
    '/login.html': ('login.html', 'text/html; charset=utf-8'),
    '/login.js': ('login.js', 'application/javascript; charset=utf-8'),
    '/oauth-callback.html': ('oauth-callback.html', 'text/html; charset=utf-8'),
    '/task-center.html': ('task-center.html', 'text/html; charset=utf-8'),
    '/task-center.js': ('task-center.js', 'application/javascript; charset=utf-8'),
    '/research-workbench/': ('research-workbench/index.html', 'text/html; charset=utf-8'),
    '/research-workbench/index.html': ('research-workbench/index.html', 'text/html; charset=utf-8'),
    '/research-workbench/styles.css': ('research-workbench/styles.css', 'text/css; charset=utf-8'),
    '/research-workbench/workbench.js': ('research-workbench/workbench.js', 'application/javascript; charset=utf-8'),
    '/research-workbench/public-projection.js': ('research-workbench/public-projection.js', 'application/javascript; charset=utf-8'),
    '/research-workbench/preview.js': ('research-workbench/preview.js', 'application/javascript; charset=utf-8'),
}
WORKBENCH_ASSETS = {
    '/workbench/': ('admin-owner/index.html', 'text/html; charset=utf-8'),
    '/workbench/index.html': ('admin-owner/index.html', 'text/html; charset=utf-8'),
    '/workbench/legacy.html': ('index.html', 'text/html; charset=utf-8'),
    '/workbench/catalog.js': ('admin-owner/catalog.js', 'application/javascript; charset=utf-8'),
    '/workbench/task-read-adapter.js': ('admin-owner/task-read-adapter.js', 'application/javascript; charset=utf-8'),
    '/workbench/shell.js': ('admin-owner/shell.js', 'application/javascript; charset=utf-8'),
    '/workbench/shell.css': ('admin-owner/shell.css', 'text/css; charset=utf-8'),
    '/workbench/fonts/NotoSansCJKsc-Regular.otf': ('admin-owner/fonts/NotoSansCJKsc-Regular.otf', 'font/otf'),
    '/workbench/app.js': ('app.js', 'application/javascript; charset=utf-8'),
    '/workbench/data.js': ('data.js', 'application/javascript; charset=utf-8'),
    '/workbench/styles.css': ('styles.css', 'text/css; charset=utf-8'),
}

PROJECTION_TABLES = frozenset((
    'tasks', 'events', 'gateway_task_metadata', 'gateway_dependencies',
    'gateway_checkpoints'))
MODEL_TABLES = frozenset((
    'model_providers', 'model_catalog', 'role_templates', 'model_requests',
    'model_usage_events', 'model_evaluations', 'delivery_candidates',
    'candidate_reviews', 'module_settings', 'task_work_specs',
    'model_call_attempts','model_request_bindings','model_call_reservations',
    'model_request_reconciliations','model_usage_attempts',
    'model_runtime_limits','approved_skills',
    'role_instances','acceptance_checklists','model_quota_status',
    'codex_execution_intents','codex_execution_events',
    'provider_onboarding_configs'))

TWIN_MODEL_TABLES = frozenset((
    'role_instances', 'model_requests', 'model_assignments',
    'delivery_candidates', 'candidate_reviews'))

ROLE_ACTION_ROLES = {
    'START_TEST_ONLY_TASK': 'TASK_EXECUTOR',
    'CREATE_CODEX_INTENT': 'TASK_EXECUTOR',
    'CANCEL_CODEX_INTENT': 'TASK_EXECUTOR',
    'SUBMIT_CANDIDATE': 'TASK_EXECUTOR',
    'REPORT_TEST_ONLY_PROGRESS': 'TASK_EXECUTOR',
    'SAVE_TEST_ONLY_CHECKPOINT': 'TASK_EXECUTOR',
    'REVIEW_CANDIDATE': 'TASK_REVIEWER',
    'REVIEW_SCOPE_CHANGE': 'TASK_REVIEWER',
    'ACCEPT_CANDIDATE': 'TASK_ACCEPTOR',
    'PREPARE_RESULT_RECOVERY': 'TASK_CENTER_ADMIN',
    'REVIEW_RESULT_RECOVERY': 'TASK_REVIEWER',
    'ACCEPT_RESULT_RECOVERY': 'TASK_ACCEPTOR',
    'RESULT_RECOVERY_STATUS': 'TASK_CENTER_ADMIN',
}


def _read_owned_secret_file(path, label):
    return read_owned_secret_file(path, label)


class _ReadOnlySupervisor(object):
    """Small projection-only facade; it never initializes or migrates."""
    def __init__(self, connection):
        self.db = connection

    def _task(self, task_id):
        row = self.db.execute('SELECT * FROM tasks WHERE task_id=?',
                              (task_id,)).fetchone()
        if row is None:
            raise KeyError(task_id)
        return dict(row)


def read_only_skill(db_path, tenant_id, skill_id, skill_version):
    """Read one exact tenant skill and verify both stored JSON and Markdown hashes."""
    if not all(isinstance(x, str) and 0 < len(x) <= 200 for x in (skill_id, skill_version)):
        raise ValueError('INVALID_SKILL_IDENTITY')
    db = _read_only_connection(db_path, ('approved_skills',))
    try:
        row = db.execute("SELECT content_json,content_sha256,review_sha256,state FROM approved_skills WHERE tenant_id=? AND skill_id=? AND skill_version=?", (tenant_id, skill_id, skill_version)).fetchone()
    finally:
        db.close()
    if row is None:
        raise LookupError('SKILL_NOT_FOUND')
    content = json.loads(row['content_json'])
    digest = hashlib.sha256(canonical(content).encode('utf-8')).hexdigest()
    if not __import__('hmac').compare_digest(digest, row['content_sha256']):
        raise ValueError('CONTENT_HASH_MISMATCH')
    if not isinstance(content, dict) or not isinstance(content.get('markdown'), str) or not isinstance(content.get('source_sha256'), str):
        raise ValueError('MARKDOWN_HASH_REQUIRED')
    markdown_sha = hashlib.sha256(content['markdown'].encode('utf-8')).hexdigest()
    if not __import__('hmac').compare_digest(markdown_sha, content['source_sha256']):
        raise ValueError('MARKDOWN_HASH_MISMATCH')
    return {'skill_id':skill_id, 'skill_version':skill_version, 'content':content,
            'content_sha256':digest, 'markdown_sha256':markdown_sha,
            'review_sha256':row['review_sha256'], 'state':row['state']}


def _read_only_connection(db_path, required_tables):
    """Open the live database in SQLite read-only mode, including WAL data."""
    from urllib.parse import quote
    uri = 'file:%s?mode=ro' % quote(os.path.realpath(db_path), safe='/')
    connection = sqlite3.connect(uri, uri=True, timeout=2)
    connection.row_factory = sqlite3.Row
    try:
        connection.execute('PRAGMA query_only=ON')
        actual = {row[0] for row in connection.execute(
            "SELECT name FROM sqlite_master WHERE type='table'")}
        missing = sorted(set(required_tables) - actual)
        if missing:
            raise ValueError('READ_SCHEMA_MISSING:' + ','.join(missing))
        return connection
    except Exception:
        connection.close()
        raise


def read_only_projection(db_path, authority_key, tenant_id, principal_id,
                         consistent_snapshot=False):
    connection = _read_only_connection(db_path, PROJECTION_TABLES)
    try:
        if consistent_snapshot:
            # Pin all projection SELECTs to one read-only SQLite snapshot.
            # The first data SELECT establishes the snapshot; close releases it.
            connection.execute('BEGIN')
        authority = TestTenantAuthority(authority_key)
        gateway = GatewayKernel.__new__(GatewayKernel)
        gateway.db = connection
        gateway.supervisor = _ReadOnlySupervisor(connection)
        gateway.tenants = authority
        return gateway.projection(authority.issue(tenant_id, principal_id))
    finally:
        connection.close()


# Server-side allowlist for the anonymous scheduling display (Owner 2026-11-14
# 13:56): only board identifiers and scheduling status counts are published.
# Task bodies, task identifiers, tenants/principals, owners, evidence refs,
# checkpoints, dependencies, internal paths and every control surface stay in
# the authenticated projection only; anything not listed here is withheld.
PUBLIC_BOARD_FIELDS = ('board_id', 'task_count', 'active_count',
                       'blocked_count', 'health')
def read_only_public_projection(db_path, authority_key, tenant_id,
                                principal_id):
    projection = read_only_projection(db_path, authority_key, tenant_id,
                                      principal_id, consistent_snapshot=True)
    public = {
        'mode': projection['mode'],
        'production_status': projection['production_status'],
        'observed_at': projection['observed_at'],
        'boards': [{field: board[field] for field in PUBLIC_BOARD_FIELDS}
                   for board in projection['boards']],
    }
    # Version the public payload only: never hash private tasks or identities.
    snapshot = json.dumps(public, sort_keys=True, separators=(',', ':'),
                          ensure_ascii=True).encode('ascii')
    public['source'] = 'task-center-public-projection'
    public['schema_version'] = 1
    public['snapshot_sha256'] = hashlib.sha256(snapshot).hexdigest()
    public['observed_at_unit'] = 'unix_seconds'
    public['observed_at_semantics'] = 'MAX_CANONICAL_TASK_LAST_EVENT_AT'
    public['valid_until'] = None
    public['freshness'] = 'UNKNOWN'
    return public


def read_only_model_projection(db_path, authority_key, tenant_id,
                               principal_id):
    connection = _read_only_connection(db_path, MODEL_TABLES)
    try:
        authority = TestTenantAuthority(authority_key)
        gateway = GatewayKernel.__new__(GatewayKernel)
        gateway.db = connection
        gateway.supervisor = _ReadOnlySupervisor(connection)
        gateway.tenants = authority
        control = ModelControl.__new__(ModelControl)
        control.gateway = gateway
        control.db = connection
        control.context = authority.issue(tenant_id, 'admin:' + principal_id)
        control.tenant_id = tenant_id
        result = control.projection()
        codex=CodexExecutionControl.__new__(CodexExecutionControl)
        codex.db=connection;codex.tenant_id=tenant_id
        result['codex_executions']=codex.projection()
        result['provider_presets']=public_presets()
        result['provider_onboarding']=onboarding_projection(connection,tenant_id)
        actual = {row[0] for row in connection.execute(
            "SELECT name FROM sqlite_master WHERE type='table'")}
        if {'execution_units','asset_preflight_checks',
                'execution_action_requests'}.issubset(actual):
            policy = ExecutionPolicyGateway.__new__(ExecutionPolicyGateway)
            policy.gateway=gateway;policy.db=connection;policy.context=control.context
            policy.tenant_id=tenant_id
            result['policy']=policy.projection()
        else:
            result['policy']={'units':[],'preflights':[],'actions':[],
                              'mode':'TEST_ONLY','external_execution':
                              'NOT_IMPLEMENTED'}
        return result
    finally:
        connection.close()


def read_only_twin_projection(db_path, authority_key, tenant_id,
                              principal_id):
    """Build one tenant-bound read snapshot without mutation capability."""
    connection = _read_only_connection(
        db_path, PROJECTION_TABLES | TWIN_MODEL_TABLES)
    try:
        authority = TestTenantAuthority(authority_key)
        gateway = GatewayKernel.__new__(GatewayKernel)
        gateway.db = connection
        gateway.supervisor = _ReadOnlySupervisor(connection)
        gateway.tenants = authority
        task_projection = gateway.projection(
            authority.issue(tenant_id, principal_id))
        model_projection = {
            'instances': [dict(x) for x in connection.execute('''SELECT
              instance_id,role_id,role_version,state,desired_state,
              current_request_id,last_checkpoint_json,updated_at
              FROM role_instances WHERE tenant_id=? ORDER BY instance_id''',
              (tenant_id,))],
            'requests': [dict(x) for x in connection.execute('''SELECT
              request_id,task_id,attempt_id,role_id,state,last_heartbeat,
              checkpoint_json,created_at,updated_at FROM model_requests
              WHERE tenant_id=? ORDER BY created_at,request_id''',
              (tenant_id,))],
            'assignments': [dict(x) for x in connection.execute('''SELECT
              task_id,attempt_id,role_id,role_version,principal_id,state,
              created_at FROM model_assignments WHERE tenant_id=?
              ORDER BY task_id,role_id''', (tenant_id,))],
            'candidates': [dict(x) for x in connection.execute('''SELECT
              candidate_id,task_id,attempt_id,artifact_sha256,
              checklist_sha256,submitted_by,reviewed_by,accepted_by,state,
              created_at,updated_at FROM delivery_candidates WHERE tenant_id=?
              ORDER BY created_at,candidate_id''', (tenant_id,))],
            'candidate_reviews': [dict(x) for x in connection.execute('''SELECT
              candidate_id,review_id,reviewer,review_kind,decision,
              observed_at FROM candidate_reviews
              WHERE tenant_id=? ORDER BY observed_at,review_id''',
              (tenant_id,))],
        }
        return build_twin_projection(task_projection, model_projection)
    finally:
        connection.close()


def read_only_execution_timeline(db_path, tenant_id, task_id, attempt_id,
                                 limit=20, offset=0):
    """Tenant- and current-attempt-bound metadata only; never expose payloads."""
    if not task_id or not attempt_id or not 1 <= limit <= 100 or not 0 <= offset <= 10000:
        raise ValueError('INVALID_TIMELINE_QUERY')
    db = _read_only_connection(db_path, {'tasks', 'gateway_task_metadata', 'events'})
    try:
        db.execute('BEGIN')
        task = db.execute("""SELECT t.attempt_id FROM tasks t JOIN gateway_task_metadata m
          ON m.task_id=t.task_id WHERE m.tenant_id=? AND t.task_id=?""",
          (tenant_id, task_id)).fetchone()
        if task is None or task['attempt_id'] != attempt_id:
            raise LookupError('TASK_OR_ATTEMPT_NOT_FOUND')
        tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        parts = ["""SELECT observed_at AS at, 'task_event' AS source, kind,
                   event_id AS sort_id FROM events WHERE task_id=? AND attempt_id=?"""]
        params = [task_id, attempt_id]
        missing = []
        if 'model_requests' in tables:
            parts.append("""SELECT last_heartbeat AS at, 'heartbeat' AS source,
              'HEARTBEAT' AS kind, request_id AS sort_id FROM model_requests
              WHERE tenant_id=? AND task_id=? AND attempt_id=? AND last_heartbeat IS NOT NULL""")
            params += [tenant_id, task_id, attempt_id]
        else: missing.append('model_requests')
        if {'codex_execution_intents','codex_execution_events'}.issubset(tables):
            parts.append("""SELECT e.observed_at AS at, 'codex_event' AS source,
              e.event_kind AS kind, e.intent_id || ':' || e.event_id AS sort_id
              FROM codex_execution_events e JOIN codex_execution_intents i
              ON i.tenant_id=e.tenant_id AND i.intent_id=e.intent_id
              WHERE i.tenant_id=? AND i.task_id=? AND i.attempt_id=? AND e.accepted=1""")
            params += [tenant_id, task_id, attempt_id]
        else: missing.append('codex_execution_events')
        rows = db.execute('SELECT * FROM (' + ' UNION ALL '.join(parts) +
          ') ORDER BY at DESC, source ASC, sort_id ASC LIMIT ? OFFSET ?',
          params + [limit + 1, offset]).fetchall()
        kinds = {'RECEIVED','STARTED','RUNNING','SUCCESS','HOLD','FAILURE',
                 'CANCELLED','ASSIGNED','HEARTBEAT','CHECKPOINT','COMPLETED',
                 'FAILED','ACCEPTED','REJECTED','SENT_INTENT','ACKED',
                 'WAITING_APPROVAL','CANCEL_REQUESTED','EXECUTION_COMPLETED',
                 'SUCCEEDED','UNKNOWN'}
        items = [{'at': r['at'], 'source': r['source'],
                  'kind': r['kind'] if r['kind'] in kinds else 'OTHER'}
                 for r in rows[:limit]]
        return {'mode':'TEST_ONLY', 'tenant_id':tenant_id, 'task_id':task_id,
                'attempt_id':attempt_id, 'items':items,
                'next_offset':offset+limit if len(rows)>limit else None,
                'unavailable_sources':missing, 'liveness':'UNKNOWN',
                'terminal_log':'NOT_CONNECTED'}
    finally:
        db.close()


def _json_bytes(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True,
                      separators=(',', ':')).encode('utf-8')


class CodexWorkerLoop(object):
    """Optional TEST_ONLY durable dispatcher using the canonical SQLite DB."""
    def __init__(self,db_path,authority_key,tenant_id,transports,interval=1.0):
        self.db_path=db_path;self.authority_key=authority_key;self.tenant_id=tenant_id
        self.transports=transports;self.interval=interval;self.stop_event=threading.Event()
        self.thread=threading.Thread(target=self._run,name='codex-test-only-worker')
        self.thread.daemon=True
    def start(self):self.thread.start()
    def stop(self):self.stop_event.set();self.thread.join(5)
    def _run(self):
        supervisor=Supervisor(self.db_path)
        try:
            authority=TestTenantAuthority(self.authority_key)
            control=CodexExecutionControl(GatewayKernel(supervisor,authority),
              authority.issue(self.tenant_id,'admin:codex-worker'))
            control.reconcile_restart()
            while not self.stop_event.is_set():
                reconciled=control.reconcile_transport_once(self.transports)
                sent=control.dispatch_once(self.transports)
                cancelled=control.dispatch_cancel_once(self.transports)
                streamed=control.poll_transport_once(self.transports)
                if (reconciled.get('state') in ('IDLE','UNKNOWN') and sent.get('state')=='IDLE'
                        and cancelled.get('state')=='IDLE' and
                        streamed.get('state') in ('IDLE','RUNNING',
                        'WAITING_APPROVAL','CANCEL_REQUESTED')):
                    self.stop_event.wait(self.interval)
        finally:supervisor.close()


def _normalize_base_path(value):
    value = value or '/'
    if not value.startswith('/') or '//' in value or '?' in value or '#' in value:
        raise ValueError('VALID_BASE_PATH_REQUIRED')
    if not value.endswith('/'):
        value += '/'
    if value != '/' and any(part in ('', '.', '..')
                            for part in value[1:-1].split('/')):
        raise ValueError('VALID_BASE_PATH_REQUIRED')
    return value


def _normalize_external_origin(value):
    if value is None:return None
    parsed=urlsplit(value)
    if (parsed.scheme != 'https' or not parsed.netloc or parsed.path not in ('','/')
            or parsed.query or parsed.fragment or parsed.username or parsed.password):
        raise ValueError('HTTPS_EXTERNAL_ORIGIN_REQUIRED')
    return 'https://'+parsed.netloc


def build_handler(db_path, authority_key, tenant_id, principal_id,
                  model_master_key=None, admin_token=None, actor_tokens=None,
                  codex_transports=None, identity_provider=None,
                  session_store=None, outbound_enabled=False,
                  provider_connection_test_enabled=False,
                  external_origin=None, base_path='/',mcp_auth_store=None,
                  mcp_model_worker_enabled=False,mcp_dispatch_config=None,mcp_development_host=None,delivery_ledger_reader=None,handoff_host=None,ledger_bridge=None,mcp_claim_host=None,gateway_runtime=None,handoff_binding_projection_enabled=False):
    from task_delivery_observer import MetadataReader
    if handoff_host is not None:
        from task_center_handoff_host import HandoffHost
        if type(handoff_host) is not HandoffHost or handoff_host.tenant_id!=tenant_id:
            raise ValueError('EXACT_HANDOFF_HOST_REQUIRED')
        databases=handoff_host.db.execute('PRAGMA database_list').fetchall()
        if not any(row[1]=='main' and os.path.realpath(row[2])==os.path.realpath(db_path) for row in databases):
            raise ValueError('HANDOFF_HOST_DATABASE_MISMATCH')
    if ledger_bridge is not None:
        from task_center_handoff_ledger import HandoffLedgerBridge
        if (type(ledger_bridge) is not HandoffLedgerBridge or handoff_host is not ledger_bridge.host
            or handoff_host.db_path is None or os.path.realpath(handoff_host.db_path)!=os.path.realpath(db_path)):
            raise ValueError('HANDOFF_LEDGER_HOST_BINDING_REQUIRED')
        # Use the final configured host for reads; never create a Store here.
        reader_options={}
        if delivery_ledger_reader is not None:
            if (type(delivery_ledger_reader) is not MetadataReader
                    or os.path.realpath(delivery_ledger_reader.root)!=os.path.realpath(ledger_bridge.root)
                    or delivery_ledger_reader.namespace!=ledger_bridge.namespace
                    or delivery_ledger_reader.writer!=ledger_bridge.writer
                    or delivery_ledger_reader.tenant_id!=tenant_id):
                raise ValueError('HANDOFF_LEDGER_READER_BINDING_REQUIRED')
            for name in ('observation_reader','backup_observation_reader','local_backup_reader'):
                reader_options[name]=getattr(delivery_ledger_reader,name)
            if (delivery_ledger_reader.ledger_authority is not None
                    and delivery_ledger_reader.ledger_authority is not ledger_bridge):
                raise ValueError('HANDOFF_LEDGER_READER_BINDING_REQUIRED')
            if (delivery_ledger_reader.handoff_verifier is not None
                    and delivery_ledger_reader.handoff_verifier!=ledger_bridge.verify_current):
                raise ValueError('HANDOFF_LEDGER_READER_BINDING_REQUIRED')
        delivery_ledger_reader=MetadataReader(ledger_bridge.root,ledger_bridge.namespace,
            ledger_bridge.writer,tenant_id=tenant_id,ledger_authority=ledger_bridge,**reader_options)

    def host_call(method, *args):
        if ledger_bridge is None:return getattr(handoff_host,method)(*args)
        # A request owns its own existing database connection; never carry a
        # creator-thread connection into a server thread or disable checks.
        from urllib.parse import quote
        from task_center_handoff_host import HandoffHost
        from task_center_role_contract import RoleContractResolver
        connection=sqlite3.connect('file:%s?mode=rw'%quote(handoff_host.db_path,safe='/'),uri=True,timeout=5)
        connection.row_factory=sqlite3.Row
        try:
            original=handoff_host.role_contract
            contract=RoleContractResolver(connection,original.contracts,original.intake_plans) if original is not None else None
            readback=handoff_host._lifecycle_candidate_readback
            root=os.path.dirname(readback.artifacts) if readback is not None else None
            host=HandoffHost(connection,handoff_host.tenant_id,handoff_host.issuer,handoff_host.adapter,
                clock=handoff_host.clock,mcp_config=handoff_host.mcp_config,role_contract=contract,candidate_lifecycle_root=root)
            return getattr(host,method)(*args)
        finally:connection.close()

    if delivery_ledger_reader is not None and type(delivery_ledger_reader) is not MetadataReader:
        raise ValueError('EXACT_TEST_METADATA_READER_REQUIRED')
    if delivery_ledger_reader is not None and delivery_ledger_reader.tenant_id!=tenant_id:
        raise ValueError('TEST_METADATA_TENANT_MISMATCH')
    if delivery_ledger_reader is not None and session_store is not None and session_store.tenant_id!=tenant_id:
        raise ValueError('TEST_METADATA_SESSION_TENANT_MISMATCH')
    mcp_dispatch_config=validate_dispatch_config(mcp_dispatch_config)
    actor_tokens = dict(actor_tokens or {})
    codex_transports = dict(codex_transports or {})
    base_path = _normalize_base_path(base_path)
    external_origin = _normalize_external_origin(external_origin)
    external_host = (urlsplit(external_origin).netloc
                     if external_origin is not None else None)
    class TaskCenterHandler(BaseHTTPRequestHandler):
        server_version = 'XuanjunTaskCenter/1.0-TEST_ONLY'

        def log_message(self, fmt, *args):
            # Never log query strings (OAuth codes/state) or request bodies.
            sys.stderr.write('task-center-app: %s %s\n' %
                             (self.command, self.path.split('?', 1)[0]))

        def _send(self, status, body, content_type, extra_headers=None):
            self.send_response(status)
            self.send_header('Content-Type', content_type)
            self.send_header('Content-Length', str(len(body)))
            self.send_header('Cache-Control', 'no-store')
            self.send_header('X-Content-Type-Options', 'nosniff')
            self.send_header('Referrer-Policy', 'no-referrer')
            self.send_header('Content-Security-Policy',
                             "default-src 'self'; object-src 'none'; "
                             "frame-ancestors 'none'")
            for name, value in (extra_headers or []):
                self.send_header(name, value)
            self.end_headers()
            self.wfile.write(body)

        def _read_bounded_body(self, limit=65536):
            previous=self.connection.gettimeout()
            deadline=time.monotonic()+MCP_BODY_READ_TIMEOUT_SECONDS
            try:return self._read_bounded_body_inner(limit,deadline)
            except socket.timeout:raise ValueError('BODY_TIMEOUT')
            finally:self.connection.settimeout(previous)

        def _body_read(self,size,deadline):
            parts=[];remaining=size
            while remaining:
                budget=deadline-time.monotonic()
                if budget<=0:raise ValueError('BODY_TIMEOUT')
                self.connection.settimeout(budget)
                reader=getattr(self.rfile,'read1',self.rfile.read)
                chunk=reader(min(remaining,8192))
                if not chunk:raise ValueError('BODY_INCOMPLETE')
                parts.append(chunk);remaining-=len(chunk)
            return b''.join(parts)

        def _body_readline(self,limit,deadline):
            value=b''
            while len(value)<limit:
                value+=self._body_read(1,deadline)
                if value.endswith(b'\r\n'):return value
            raise ValueError('CHUNK_HEADER_REJECTED')

        def _read_bounded_body_inner(self, limit, deadline):
            """Read a bounded request body without assuming Content-Length.

            nginx may forward an HTTP/1.1 request using chunked transfer
            encoding.  Reject ambiguous framing and trailers, and keep the
            same 64 KiB application limit for both framing modes.
            """
            length_values=self.headers.get_all('Content-Length') or []
            transfer_values=self.headers.get_all('Transfer-Encoding') or []
            if len(length_values)>1 or len(transfer_values)>1:
                raise ValueError('BODY_FRAMING_CONFLICT')
            length_value=(length_values[0] if length_values else None)
            transfer=(transfer_values[0] if transfer_values else None)
            if transfer is not None:
                if length_value is not None:
                    raise ValueError('BODY_FRAMING_CONFLICT')
                encodings=[x.strip().lower() for x in transfer.split(',')]
                if encodings!=['chunked']:
                    raise ValueError('TRANSFER_ENCODING_REJECTED')
                chunks=[];total=0;chunk_count=0
                while True:
                    line=self._body_readline(130,deadline)
                    if len(line)>129:
                        raise ValueError('CHUNK_HEADER_REJECTED')
                    size_text=line[:-2].split(b';',1)[0]
                    if (not size_text or any(char not in
                            b'0123456789abcdefABCDEF' for char in size_text)):
                        raise ValueError('CHUNK_HEADER_REJECTED')
                    size=int(size_text,16)
                    if size<0 or total+size>limit:
                        raise ValueError('BODY_LIMIT')
                    if size==0:
                        # Trailers are unnecessary for these JSON/form
                        # endpoints and create avoidable ambiguity.
                        if self._body_readline(4098,deadline)!=b'\r\n':
                            raise ValueError('CHUNK_TRAILER_REJECTED')
                        break
                    chunk_count+=1
                    if chunk_count>1024:
                        raise ValueError('CHUNK_COUNT_LIMIT')
                    chunk=self._body_read(size,deadline)
                    if self._body_read(2,deadline)!=b'\r\n':
                        raise ValueError('BODY_INCOMPLETE')
                    chunks.append(chunk);total+=size
                if total<1:raise ValueError('BODY_LIMIT')
                return b''.join(chunks)
            if length_value is None:
                raise ValueError('BODY_LENGTH_REQUIRED')
            if (not length_value or any(char<'0' or char>'9'
                    for char in length_value)):
                raise ValueError('BODY_LENGTH_REJECTED')
            length=int(length_value,10)
            if length<1 or length>limit:raise ValueError('BODY_LIMIT')
            return self._body_read(length,deadline)

        def _mcp_challenge(self,scope,close=False):
            metadata=((external_origin or
              ('http://'+self.headers.get('Host')))+
              (base_path if base_path!='/' else '/')+
              '.well-known/oauth-protected-resource')
            extra=[('WWW-Authenticate',
              'Bearer resource_metadata="%s", scope="%s"'%(metadata,scope))]
            if close:extra.append(('Connection','close'))
            self._send(401,_json_bytes({'error':'MCP_AUTH_REQUIRED'}),
              'application/json; charset=utf-8',extra)

        def _mcp_diagnostic(self,stage,code):
            # Callers supply only fixed internal stages and exact allowlisted codes.
            sys.stderr.write('task-center-app: diagnostic '+json.dumps(
              {'event':'MCP_REJECTION','stage':stage,'code':code},
              sort_keys=True,separators=(',',':'))+chr(10))

        def _mcp_post_rejection(self,path,exc,stage=None):
            allowed=frozenset((
              'BODY_FRAMING_CONFLICT','TRANSFER_ENCODING_REJECTED',
              'CHUNK_HEADER_REJECTED','CHUNK_TRAILER_REJECTED',
              'CHUNK_COUNT_LIMIT','BODY_LIMIT',
              'BODY_LENGTH_REQUIRED','BODY_LENGTH_REJECTED','BODY_INCOMPLETE',
              'BODY_TIMEOUT',
              'JSON_INVALID','JSON_OBJECT_REQUIRED','DCR_OBJECT_REQUIRED',
              'DCR_REDIRECT_URIS_REQUIRED','CHATGPT_REDIRECT_URI_REQUIRED',
              'PUBLIC_PKCE_CLIENT_REQUIRED','DCR_GRANT_TYPES_REJECTED',
              'CODE_RESPONSE_ONLY','OAUTH_TOKEN_PARAMETERS_REQUIRED',
              'OAUTH_GRANT_REJECTED','OAUTH_RESOURCE_MISMATCH',
              'OAUTH_CODE_OR_PKCE_REJECTED','OAUTH_CODE_REPLAY_REJECTED',
              'OAUTH_REFRESH_REJECTED','OAUTH_REFRESH_REPLAY_REJECTED','OAUTH_CURRENT_FORMAL_SESSION_REQUIRED',
              'MCP_DISPATCH_HOST_BINDING_REQUIRED','MCP_DISPATCH_WORKER_DISABLED',
              'TASK_DISPATCH_ROLE_NOT_SUPPORTED','TASK_DISPATCH_EXISTING_REQUEST_REQUIRED',
              'MCP_WORKER_TRUSTED_PLAN_REQUIRED','MCP_WORKER_AUTHORITY_CHANGED',
              'MCP_WORKER_PERMISSION_REVOKED','MCP_WORKER_BINDING_REQUIRED',
              'TASK_CONTRACT_UNKNOWN',
              'HOLD_APPROVED_NATIVE_TEST_PLAN_REQUIRED',
              'MCP_DISPATCH_SUBMIT_SCOPE_REQUIRED','STALE_TASK_ATTEMPT',
              'PROJECT_TASK_NOT_VISIBLE','ROLE_NOT_ALLOWED_BY_HOST',
              'CURRENT_ADMITTED_WRITER_REQUIRED','CURRENT_WRITER_AUTHORITY_REQUIRED',
              'IDEMPOTENCY_BINDING_CONFLICT','IDEMPOTENCY_CONFLICT',
              'REQUEST_NOT_VISIBLE','ASSIGNMENT_BINDING_CONFLICT',
              'CURRENT_TRUSTED_ASSIGNMENT_REQUIRED',
              'ASSIGNMENT_CHANGED_BEFORE_QUEUE_COMMIT','WRITER_CHANGED_BEFORE_QUEUE_COMMIT'))
            detail=str(exc)
            if isinstance(exc,(UnicodeDecodeError,json.JSONDecodeError)):
                detail='JSON_INVALID'
            public_submit={
              'EXACT_MCP_SUBMIT_REQUIRED':'MCP_REQUEST_CONTRACT_REJECTED',
              'VALID_PROJECT_ID_REQUIRED':'MCP_REQUEST_CONTRACT_REJECTED',
              'VALID_INPUT_TEXT_REQUIRED':'MCP_REQUEST_CONTRACT_REJECTED',
              'VALID_IDEMPOTENCY_KEY_REQUIRED':'MCP_REQUEST_CONTRACT_REJECTED',
              'VALID_CONNECTION_ID_REQUIRED':'MCP_REQUEST_CONTRACT_REJECTED',
              'MCP_INPUT_LIMIT':'MCP_REQUEST_CONTRACT_REJECTED',
              'TASK_TYPE_NOT_SUPPORTED':'MCP_REQUEST_CONTRACT_REJECTED',
              'MCP_OUTPUT_LIMIT':'MCP_REQUEST_CONTRACT_REJECTED',
              'TASK_CONTRACT_UNKNOWN':'TASK_CONTRACT_UNKNOWN',
              'TASK_INTAKE_PERMISSION_REQUIRED':'TASK_INTAKE_PERMISSION_REQUIRED',
              'TASK_INTAKE_ROLE_REQUIRED':'TASK_INTAKE_ROLE_REQUIRED',
              'TASK_INTAKE_ENTRY_REQUIRED':'TASK_INTAKE_ENTRY_REQUIRED',
              'MCP_SUBMIT_SCOPE_REQUIRED':'MCP_SUBMIT_SCOPE_REQUIRED',
              'MCP_SUBMIT_IDENTITY_MISMATCH':'MCP_SUBMIT_IDENTITY_MISMATCH',
              'MCP_PROJECT_SCOPE_REJECTED':'MCP_PROJECT_SCOPE_REJECTED',
              'MCP_IDEMPOTENCY_CONFLICT':'MCP_IDEMPOTENCY_CONFLICT',
              'MCP_IDEMPOTENCY_BINDING_CONFLICT':'MCP_IDEMPOTENCY_CONFLICT',
              'MCP_MODEL_OUTBOUND_DISABLED':'MCP_EXECUTION_DISABLED',
              'ACTIVE_MODEL_CONNECTION_REQUIRED':'MCP_MODEL_ADMISSION_HOLD',
              'MODEL_CAPABILITY_OR_FREE_QUOTA_HOLD':'MCP_MODEL_ADMISSION_HOLD',
              'MCP_QUEUED_REQUEST_RECONCILIATION_FAILED':
                'MCP_PERSISTENCE_RECONCILIATION_HOLD',
              'MCP_QUEUED_BINDING_CAS_FAILED':
                'MCP_PERSISTENCE_RECONCILIATION_HOLD',
              'MCP_REQUEST_ID_RECONCILIATION_FAILED':
                'MCP_PERSISTENCE_RECONCILIATION_HOLD'}
            diagnostic_codes=allowed|frozenset(public_submit)|frozenset((
              'EXACT_DEVELOPMENT_RPC_REQUIRED','EXACT_DEVELOPMENT_ARGUMENTS_REQUIRED',
              'BOUNDED_DEVELOPMENT_ARGUMENTS_REQUIRED','EXACT_DEVELOPMENT_EVENT_ID_REQUIRED',
              'DEVELOPMENT_HOST_ACTION_REQUIRED','DEVELOPMENT_OAUTH_SCOPE_REQUIRED',
              'DEVELOPMENT_OAUTH_IDENTITY_MISMATCH','CURRENT_PINNED_DEVELOPMENT_SCOPE_REQUIRED',
              'CURRENT_DEVELOPMENT_ROLE_REQUIRED','CANONICAL_DEVELOPMENT_IDENTITY_REQUIRED',
              'EXACT_REGISTERED_DEVELOPER_MAPPING_REQUIRED','EXISTING_SIGNED_REGISTRATION_HOST_REQUIRED',
              'CURRENT_FIXED_IMPORT_BINDING_REQUIRED','EXISTING_REGISTRATION_CUSTODY_REQUIRED',
              'CURRENT_FIXED_IMPORT_CALLER_REQUIRED','MCP_DEVELOPMENT_HOST_UNAVAILABLE',
              'TRUSTED_CLAIM_HOST_UNAVAILABLE','MCP_COMPLETION_HOST_BINDING_REQUIRED',
              'MCP_COMPLETION_SCOPE_REQUIRED','MCP_COMPLETION_IDENTITY_MISMATCH',
              'RECOVERY_HOST_BINDING_REQUIRED','RECOVERY_OAUTH_SCOPE_REQUIRED',
              'RECOVERY_TENANT_PROJECT_REQUIRED'))
            internal_code=detail if detail in diagnostic_codes else (
              'UNCLASSIFIED_TYPE_ERROR' if isinstance(exc,TypeError) else 'UNCLASSIFIED_VALUE_ERROR')
            stage=stage or ('DCR_REGISTER' if path=='/oauth/register' else
              'TOKEN' if path=='/oauth/token' else 'MCP')
            self._mcp_diagnostic(stage,internal_code)
            detail=public_submit.get(detail,detail)
            allowed=allowed|frozenset(public_submit.values())
            if detail not in allowed:
                detail='REQUEST_REJECTED'
            self.close_connection=True
            stage=stage or ('DCR_REGISTER' if path=='/oauth/register' else
              'TOKEN' if path=='/oauth/token' else 'MCP')
            sys.stderr.write('task-center-app: reject stage=%s code=%s\n'%(
              stage,detail))
            if path=='/mcp' and detail=='OAUTH_CURRENT_FORMAL_SESSION_REQUIRED':
                self._mcp_challenge('task:submit',close=True);return
            if path=='/oauth/register':
                error=('invalid_redirect_uri' if detail in (
                  'DCR_REDIRECT_URIS_REQUIRED','CHATGPT_REDIRECT_URI_REQUIRED')
                  else 'invalid_client_metadata')
                body={'error':error,
                      'error_description':detail}
            elif path=='/oauth/token' and detail in (
                    'OAUTH_CODE_OR_PKCE_REJECTED','OAUTH_CODE_REPLAY_REJECTED',
                    'OAUTH_REFRESH_REJECTED','OAUTH_REFRESH_REPLAY_REJECTED','OAUTH_CURRENT_FORMAL_SESSION_REQUIRED'):
                body={'error':'invalid_grant','error_description':detail}
            else:
                body={'error':'invalid_request','error_description':detail}
            if stage=='MCP_TASK_SUBMIT' and getattr(self,'_mcp_request_ref',None):
                body['request_ref']=self._mcp_request_ref
                body['supervisory_alert']='NOT_DELIVERED'
                sys.stderr.write('task-center-app: intake request_ref=%s code=%s alert=NOT_DELIVERED\n'%(self._mcp_request_ref,detail))
            self._send(400,_json_bytes(body),'application/json; charset=utf-8',
              [('Connection','close')])

        def do_GET(self):
            if not self._host_allowed():
                self._send(421,_json_bytes({'error':'LOOPBACK_HOST_REQUIRED'}),
                  'application/json; charset=utf-8');return
            path = self._route_path()
            if path is None:
                self._send(404,b'not found\n','text/plain; charset=utf-8');return
            if path == '/api/admin/handoff-event':
                from task_center_handoff_host import FormalHandoffIdentityProvider
                if handoff_host is None or session_store is None or not isinstance(identity_provider,FormalHandoffIdentityProvider) or isinstance(identity_provider,FileTestIdentityProvider):
                    self._send(503,_json_bytes({'error':'HANDOFF_HOST_UNAVAILABLE'}),'application/json; charset=utf-8');return
                session=self._session()
                if session is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),'application/json; charset=utf-8');return
                try:
                    if identity_provider.is_formal_session(session) is not True:raise ValueError('FORMAL_SESSION_REQUIRED')
                    query=__import__('urllib.parse').parse.parse_qs(urlsplit(self.path).query,keep_blank_values=True)
                    if set(query)!={'task_id','attempt_id','event_id'} or any(len(v)!=1 for v in query.values()):raise ValueError('EXACT_READ_REQUIRED')
                    result=host_call('read_receipt',session,query['task_id'][0],query['attempt_id'][0],query['event_id'][0])
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8')
                except Exception:
                    self._send(404,_json_bytes({'error':'HANDOFF_RECEIPT_UNAVAILABLE'}),'application/json; charset=utf-8')
                return
            if path == '/healthz':
                worker=getattr(self.server,'mcp_worker',None)
                worker_thread=getattr(worker,'thread',None)
                worker_state=('RUNNING' if worker_thread is not None and
                  worker_thread.is_alive() else 'DISABLED' if worker is None
                  else 'STOPPED')
                self._send(200, _json_bytes({'state':'UP','mode':'TEST_ONLY',
                  'outbound':'DISABLED' if not outbound_enabled else
                  'TEST_FIXTURE_ONLY','provider_connection_test':
                  'ENABLED' if provider_connection_test_enabled else 'DISABLED',
                  'mcp_model_worker':worker_state,
                  'correction_observer':(self.server.correction_observer.status if getattr(self.server,'correction_observer',None) is not None else {'state':'DISABLED'})}),
                  'application/json; charset=utf-8');return
            if path == '/readyz':
                try:
                    connection=_read_only_connection(db_path,PROJECTION_TABLES)
                    connection.close()
                    self._send(200,_json_bytes({'state':'READY','mode':'TEST_ONLY',
                      'identity_adapter':('CONFIGURED' if identity_provider else
                      'NOT_CONFIGURED')}),'application/json; charset=utf-8')
                except Exception as exc:
                    self._send(503,_json_bytes({'state':'NOT_READY',
                      'detail':str(exc)}),'application/json; charset=utf-8')
                return
            if path == '/.well-known/oauth-protected-resource':
                if mcp_auth_store is None:
                    self._send(404,b'not found\n','text/plain; charset=utf-8');return
                self._send(200,_json_bytes(
                  mcp_auth_store.protected_resource_metadata()),
                  'application/json; charset=utf-8');return
            if path == '/.well-known/oauth-authorization-server':
                if mcp_auth_store is None:
                    self._send(404,b'not found\n','text/plain; charset=utf-8');return
                base=(external_origin or ('http://'+self.headers.get('Host')))+(
                  base_path[:-1] if base_path!='/' else '')
                self._send(200,_json_bytes(
                  mcp_auth_store.authorization_server_metadata(base)),
                  'application/json; charset=utf-8');return
            if path == '/oauth/authorize':
                if mcp_auth_store is None:
                    self._send(404,b'not found\n','text/plain; charset=utf-8');return
                session=self._session()
                if session is None:
                    target=self.path
                    self.send_response(302);self.send_header('Location',
                      self._external_path('/login.html')+'?next='+
                      __import__('urllib.parse').parse.quote(target,safe=''))
                    self.send_header('Cache-Control','no-store');self.end_headers();return
                if not {'TASK_CENTER_ADMIN','TASK_EXECUTOR','TASK_REVIEWER','TASK_ACCEPTOR'}.intersection(session['roles']):
                    self._send(403,_json_bytes({'error':'MCP_OWNER_REQUIRED'}),
                      'application/json; charset=utf-8');return
                try:
                    query=__import__('urllib.parse').parse.parse_qs(
                      urlsplit(self.path).query,keep_blank_values=True)
                    params={key:values[-1] for key,values in query.items()}
                    location=mcp_auth_store.authorize(session,params)
                    self.send_response(302);self.send_header('Location',location)
                    self.send_header('Cache-Control','no-store');self.end_headers()
                except Exception as exc:
                    self._send(400,_json_bytes({'error':type(exc).__name__,
                      'detail':str(exc)}),'application/json; charset=utf-8')
                return
            if path == '/mcp':
                self._send(405,_json_bytes({'error':'MCP_POST_REQUIRED'}),
                  'application/json; charset=utf-8',[('Allow','POST')]);return
            if path == '/api/session':
                session=self._session()
                if session is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),
                      'application/json; charset=utf-8');return
                self._send(200,_json_bytes({'principal_id':session['principal_id'],
                  'tenant_id':session['tenant_id'],'roles':session['roles'],
                  'expires_at':session['expires_at']}),
                  'application/json; charset=utf-8');return
            if path == '/api/public-projection':
                # Anonymous scheduling display: server-side allowlist fields
                # only; fail closed without echoing exception details.
                try:
                    self._send(200, _json_bytes(read_only_public_projection(
                               db_path, authority_key, tenant_id,
                               principal_id)),
                               'application/json; charset=utf-8')
                except Exception:
                    self._send(503,_json_bytes(
                      {'error':'PUBLIC_PROJECTION_UNAVAILABLE'}),
                      'application/json; charset=utf-8')
                return
            if (session_store is not None and path in ('/','/index.html',
                    '/admin.html','/workbench/','/workbench/index.html',
                    '/workbench/legacy.html') and
                    self._session() is None):
                self.send_response(302);self.send_header('Location',self._external_path('/login.html'))
                self.send_header('Cache-Control','no-store');self.end_headers();return
            if path == '/api/projection':
                if session_store is not None and self._session() is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),
                      'application/json; charset=utf-8');return
                try:
                    self._send(200, _json_bytes(read_only_projection(
                               db_path, authority_key, tenant_id,
                               principal_id)),
                               'application/json; charset=utf-8')
                except Exception as exc:
                    self._send(500, _json_bytes({
                        'mode': 'TEST_ONLY', 'error': type(exc).__name__,
                        'detail': str(exc), 'production_status':
                        'NOT_IMPLEMENTED'}),
                        'application/json; charset=utf-8')
                return
            if path in ('/api/admin/delivery-ledger','/api/admin/delivery-handoff','/api/admin/delivery-observer'):
                if not self._delivery_admin_allowed():
                    self._send(403,_json_bytes({'error':'ADMIN_REQUIRED'}),'application/json; charset=utf-8');return
                from task_delivery_observer import observer_status
                if path == '/api/admin/delivery-observer':
                    self._send(200,_json_bytes(observer_status()),'application/json; charset=utf-8');return
                if delivery_ledger_reader is None:
                    self._send(503,_json_bytes({'state':'UNAVAILABLE','writer_verification':'UNKNOWN'}),'application/json; charset=utf-8');return
                try:
                    headers=None
                    if path == '/api/admin/delivery-handoff':
                        query=__import__('urllib.parse').parse.parse_qs(urlsplit(self.path).query,keep_blank_values=True)
                        filename='xuanjun-task-handoff.json'
                        if set(query)=={'scope'} and query['scope']==['ledger-self-observation']:
                            result=delivery_ledger_reader.export_observations()
                            filename='xuanjun-observation-evidence.json'
                        elif set(query)=={'task_id'} and len(query['task_id'])==1:
                            result=delivery_ledger_reader.export(query['task_id'][0])
                        else:raise ValueError('EXACT_EXPORT_SCOPE_REQUIRED')
                        headers=[('Content-Disposition','attachment; filename="'+filename+'"')]
                    else:result=delivery_ledger_reader.view()
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8',headers)
                except Exception:
                    self._send(503,_json_bytes({'state':'UNAVAILABLE','writer_verification':'UNKNOWN'}),'application/json; charset=utf-8')
                return
            if path == '/api/admin/handoff-binding-status':
                if handoff_binding_projection_enabled is not True:
                    self._send(404,_json_bytes({'error':'NOT_FOUND'}),'application/json; charset=utf-8');return
                def formal_admin():
                    from task_center_handoff_host import FormalHandoffIdentityProvider
                    try:
                        session=self._session()
                        return (session_store is not None and session_store.tenant_id==tenant_id
                            and session is not None and session.get('tenant_id')==tenant_id
                            and 'TASK_CENTER_ADMIN' in session.get('roles',[])
                            and isinstance(identity_provider,FormalHandoffIdentityProvider)
                            and identity_provider.is_formal_session(session) is True)
                    except Exception:return False
                if not formal_admin():
                    self._send(403,_json_bytes({'error':'FORMAL_ADMIN_REQUIRED'}),'application/json; charset=utf-8');return
                try:
                    query=__import__('urllib.parse').parse.parse_qs(urlsplit(self.path).query,keep_blank_values=True)
                    if set(query)!={'task_id','attempt_id','principal_id'} or any(len(v)!=1 for v in query.values()):
                        raise ValueError('EXACT_BINDING_QUERY_REQUIRED')
                    from task_center_binding_projection import read_binding_status
                    result=read_binding_status(db_path,tenant_id,**{k:v[0] for k,v in query.items()})
                    if not formal_admin():
                        self._send(403,_json_bytes({'error':'FORMAL_ADMIN_REQUIRED'}),'application/json; charset=utf-8');return
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8')
                except LookupError:
                    self._send(404,_json_bytes({'error':'BINDING_TARGET_UNAVAILABLE'}),'application/json; charset=utf-8')
                except ValueError:
                    self._send(400,_json_bytes({'error':'EXACT_BINDING_QUERY_REQUIRED'}),'application/json; charset=utf-8')
                except Exception:
                    self._send(503,_json_bytes({'error':'BINDING_STATUS_UNAVAILABLE'}),'application/json; charset=utf-8')
                return
            if path == '/api/admin/model-control':
                if not self._admin_allowed():
                    self._send(403, _json_bytes({'error':'ADMIN_REQUIRED'}),
                               'application/json; charset=utf-8'); return
                try:
                    self._send(200, _json_bytes(read_only_model_projection(
                               db_path, authority_key, tenant_id,
                               principal_id)),
                               'application/json; charset=utf-8')
                except Exception as exc:
                    self._send(400,_json_bytes({'error':str(exc)}),
                               'application/json; charset=utf-8')
                return
            if path == '/api/admin/skill-readback':
                # Full content is restricted to an authenticated tenant administrator.
                try:
                    session = self._session()
                    admin = self._admin_allowed()
                except Exception:
                    self._send(503,_json_bytes({'error':'SKILL_READBACK_UNAVAILABLE'}),'application/json; charset=utf-8'); return
                if session is None or not admin:
                    self._send(403,_json_bytes({'error':'ADMIN_REQUIRED'}),'application/json; charset=utf-8'); return
                if session.get('tenant_id') != tenant_id:
                    self._send(403,_json_bytes({'error':'TENANT_MISMATCH'}),'application/json; charset=utf-8'); return
                try:
                    query=__import__('urllib.parse').parse.parse_qs(urlsplit(self.path).query,keep_blank_values=True)
                    if set(query) != {'skill_id','skill_version'} or any(len(v)!=1 for v in query.values()):
                        raise ValueError('INVALID_SKILL_QUERY')
                    result=read_only_skill(db_path,tenant_id,query['skill_id'][0],query['skill_version'][0])
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8')
                except LookupError:
                    self._send(404,_json_bytes({'error':'SKILL_NOT_FOUND'}),'application/json; charset=utf-8')
                except (ValueError, TypeError):
                    self._send(400,_json_bytes({'error':'SKILL_READBACK_INVALID'}),'application/json; charset=utf-8')
                except Exception:
                    self._send(503,_json_bytes({'error':'SKILL_READBACK_UNAVAILABLE'}),'application/json; charset=utf-8')
                return
            if path == '/api/admin/execution-timeline':
                if not self._admin_allowed():
                    self._send(403,_json_bytes({'error':'ADMIN_REQUIRED'}),
                               'application/json; charset=utf-8'); return
                session = self._session()
                if session is not None and session.get('tenant_id') != tenant_id:
                    self._send(403,_json_bytes({'error':'TENANT_MISMATCH'}),
                               'application/json; charset=utf-8'); return
                try:
                    query=__import__('urllib.parse').parse.parse_qs(
                      urlsplit(self.path).query,keep_blank_values=True)
                    if not set(query).issubset({'task_id','attempt_id','limit','offset'}) or any(len(v)!=1 for v in query.values()):
                        raise ValueError('INVALID_TIMELINE_QUERY')
                    result=read_only_execution_timeline(db_path,tenant_id,
                      query.get('task_id',[''])[0],query.get('attempt_id',[''])[0],
                      int(query.get('limit',['20'])[0]),int(query.get('offset',['0'])[0]))
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8')
                except LookupError:
                    self._send(404,_json_bytes({'error':'TASK_OR_ATTEMPT_NOT_FOUND'}),'application/json; charset=utf-8')
                except (ValueError, OverflowError):
                    self._send(400,_json_bytes({'error':'INVALID_TIMELINE_QUERY'}),'application/json; charset=utf-8')
                except Exception:
                    self._send(500,_json_bytes({'error':'TIMELINE_UNAVAILABLE'}),'application/json; charset=utf-8')
                return
            if path == '/api/admin/digital-twin':
                if not self._admin_allowed():
                    self._send(403, _json_bytes({'error':'ADMIN_REQUIRED'}),
                               'application/json; charset=utf-8'); return
                try:
                    self._send(200, _json_bytes(read_only_twin_projection(
                               db_path, authority_key, tenant_id,
                               principal_id)),
                               'application/json; charset=utf-8')
                except Exception as exc:
                    self._send(500, _json_bytes({
                        'mode':'TEST_ONLY','error':type(exc).__name__,
                        'detail':str(exc),
                        'production_status':'NOT_IMPLEMENTED'}),
                        'application/json; charset=utf-8')
                return
            if path == '/api/admin/workbench':
                if not self._admin_allowed():
                    self._send(403, _json_bytes({'error':'ADMIN_REQUIRED'}),
                               'application/json; charset=utf-8'); return
                try:
                    tasks=read_only_projection(db_path,authority_key,
                                               tenant_id,principal_id)
                    models=read_only_model_projection(db_path,authority_key,
                                                      tenant_id,principal_id)
                    models['tenant_id']=tenant_id
                    result=build_admin_projection(tasks,models,int(time.time()))
                    self._send(200,_json_bytes(result),
                               'application/json; charset=utf-8')
                except Exception as exc:
                    self._send(500,_json_bytes({
                        'mode':'TEST_ONLY','error':type(exc).__name__,
                        'detail':str(exc),
                        'production_status':'NOT_IMPLEMENTED'}),
                        'application/json; charset=utf-8')
                return
            workbench_asset = WORKBENCH_ASSETS.get(path)
            if workbench_asset is not None:
                with open(os.path.join(WORKBENCH_ROOT,
                                       workbench_asset[0]), 'rb') as stream:
                    self._send(200,stream.read(),workbench_asset[1])
                return
            asset = ASSETS.get(path)
            if asset is None:
                self._send(404, b'not found\n', 'text/plain; charset=utf-8')
                return
            with open(os.path.join(ASSET_ROOT, asset[0]), 'rb') as stream:
                self._send(200, stream.read(), asset[1])

        def do_POST(self):
            if not self._host_allowed():
                self._send(421,_json_bytes({'error':'HOST_REQUIRED'}),
                  'application/json; charset=utf-8');return
            path = self._route_path()
            if path is None:
                self._send(404,b'not found\n','text/plain; charset=utf-8');return
            if path in ('/oauth/register','/oauth/token','/mcp'):
                return self._mcp_post(path)
            if not self._origin_allowed():
                self._send(403,_json_bytes({'error':'SAME_ORIGIN_REQUIRED'}),
                  'application/json; charset=utf-8');return
            if path == '/api/session/login':
                return self._login()
            if path == '/api/session/logout':
                session=self._session();token=self._session_token()
                if session is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),
                      'application/json; charset=utf-8');return
                if not session_store.verify_csrf(session,
                        self.headers.get('X-CSRF-Token')):
                    self._send(403,_json_bytes({'error':'CSRF_REQUIRED'}),
                      'application/json; charset=utf-8');return
                session_store.revoke(token)
                self._send(200,_json_bytes({'state':'LOGGED_OUT'}),
                  'application/json; charset=utf-8', [('Set-Cookie',
                  session_store.COOKIE+'=; Path='+base_path+'; HttpOnly; SameSite=Strict; '+self._secure_cookie()+'Max-Age=0'),
                  ('Set-Cookie',session_store.CSRF_COOKIE+
                   '=; Path='+base_path+'; SameSite=Strict; '+self._secure_cookie()+'Max-Age=0')]);return
            if path == '/api/admin/handoff-reference':
                from task_center_handoff_host import FormalHandoffIdentityProvider
                if handoff_host is None or session_store is None or not isinstance(identity_provider,FormalHandoffIdentityProvider) or isinstance(identity_provider,FileTestIdentityProvider):
                    self._send(503,_json_bytes({'error':'HANDOFF_HOST_UNAVAILABLE'}),'application/json; charset=utf-8');return
                session=self._session()
                if session is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),'application/json; charset=utf-8');return
                if not session_store.verify_csrf(session,self.headers.get('X-CSRF-Token')):
                    self._send(403,_json_bytes({'error':'CSRF_REQUIRED'}),'application/json; charset=utf-8');return
                try:
                    if identity_provider.is_formal_session(session) is not True:raise ValueError('FORMAL_SESSION_REQUIRED')
                    length=int(self.headers.get('Content-Length','0'))
                    if length<2 or length>8192:raise ValueError('BODY_LIMIT')
                    value=json.loads(self.rfile.read(length).decode('utf-8'))
                    if not isinstance(value,dict) or set(value) not in ({'task_id','attempt_id','handoff_version'}, {'task_id','attempt_id','handoff_version','parent_event_id'}):raise ValueError('EXACT_REFERENCE_REQUEST_REQUIRED')
                    result=host_call('issue_reference',session,value['task_id'],value['attempt_id'],value['handoff_version'],value.get('parent_event_id'))
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8')
                except Exception:
                    self._send(409,_json_bytes({'error':'HANDOFF_REFERENCE_UNAVAILABLE'}),'application/json; charset=utf-8')
                return
            if path == '/api/admin/handoff-event':
                from task_center_handoff_host import FormalHandoffIdentityProvider
                if handoff_host is None or session_store is None or not isinstance(identity_provider,FormalHandoffIdentityProvider) or isinstance(identity_provider,FileTestIdentityProvider):
                    self._send(503,_json_bytes({'error':'HANDOFF_HOST_UNAVAILABLE'}),'application/json; charset=utf-8');return
                session=self._session()
                if session is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),'application/json; charset=utf-8');return
                if not session_store.verify_csrf(session,self.headers.get('X-CSRF-Token')):
                    self._send(403,_json_bytes({'error':'CSRF_REQUIRED'}),'application/json; charset=utf-8');return
                try:
                    if identity_provider.is_formal_session(session) is not True:raise ValueError('FORMAL_SESSION_REQUIRED')
                    length=int(self.headers.get('Content-Length','0'))
                    if length<2 or length>8192:raise ValueError('BODY_LIMIT')
                    value=json.loads(self.rfile.read(length).decode('utf-8'))
                    if ledger_bridge is not None and isinstance(value,dict) and value.get('ledger_event') is not None:
                        event=value['ledger_event']
                        if not isinstance(event,dict) or event.get('producer')!=ledger_bridge.writer or event.get('namespace')!=ledger_bridge.namespace:
                            raise ValueError('HANDOFF_LEDGER_HOST_BINDING_REQUIRED')
                    result=host_call('record',session,value)
                    if ledger_bridge is not None and value.get('ledger_event') is not None and result.get('state') in ('RECORDED','ALREADY_RECORDED'):
                        try:
                            publication=ledger_bridge.flush(value['task_id'],value['attempt_id'],value['event_id'])
                            current=publication['current']
                            result['ledger_publication']=('PUBLISHED' if current in ('APPENDED','DUPLICATE') else 'CONFLICT' if current=='CONFLICT' else 'PENDING_RECOVERY')
                            # Namespace-wide scan is not task-scoped authority.
                            # Its aggregate remains with the internal flush result,
                            # never in this task-authenticated HTTP response.
                        except Exception:
                            # The authenticated DB transaction already committed;
                            # caller must reconcile/retry, never report rollback.
                            result['ledger_publication']='PENDING_RECOVERY'
                    self._send(200,_json_bytes(result),'application/json; charset=utf-8')
                except Exception:
                    self._send(409,_json_bytes({'error':'HANDOFF_NOT_RECORDED'}),'application/json; charset=utf-8')
                return
            if path != '/api/admin/model-control':
                self._send(405,b'read only\n','text/plain; charset=utf-8');return
            session=self._session()
            if session_store is not None:
                if session is None:
                    self._send(401,_json_bytes({'error':'LOGIN_REQUIRED'}),
                               'application/json; charset=utf-8');return
                if not session_store.verify_csrf(session,
                        self.headers.get('X-CSRF-Token')):
                    self._send(403,_json_bytes({'error':'CSRF_REQUIRED'}),
                               'application/json; charset=utf-8');return
            elif not self._admin_allowed():
                self._send(403,_json_bytes({'error':'ADMIN_REQUIRED'}),
                           'application/json; charset=utf-8');return
            try:
                length=int(self.headers.get('Content-Length','0'))
                if length<2 or length>65536:raise ValueError('BODY_LIMIT')
                value=json.loads(self.rfile.read(length).decode('utf-8'))
                action=value.pop('action')
                required_role=ROLE_ACTION_ROLES.get(action)
                if session is not None:
                    if required_role is not None and required_role not in session['roles']:
                        self._send(403,_json_bytes({'error':'ROLE_REQUIRED',
                          'required_role':required_role}),
                          'application/json; charset=utf-8');return
                    if (required_role is None and
                            'TASK_CENTER_ADMIN' not in session['roles']):
                        self._send(403,_json_bytes({'error':'ADMIN_REQUIRED'}),
                          'application/json; charset=utf-8');return
                formal_management=getattr(session_store,'management_context',None)
                authority=formal_management(session,required_role) if callable(formal_management) else None
                if authority is not None and action in ('GRANT_APPROVAL_ROLE','ADD_TEST_AUTHORIZATION',
                        'START_TEST_ONLY_TASK','REPORT_TEST_ONLY_PROGRESS','SAVE_TEST_ONLY_CHECKPOINT'):
                    self._send(403,_json_bytes({'error':'LEGACY_AUTHORITY_ACTION_UNAVAILABLE'}),
                      'application/json; charset=utf-8');return
                supervisor, control=self._model_control(authority)
                try:
                    actor=None
                    if required_role is not None:
                        actor=session['principal_id'] if authority is not None else self._actor_principal()
                        if actor is None:
                            raise ValueError('AUTHENTICATED_ACTOR_REQUIRED')
                        if authority is None:
                            control=ModelControl(control.gateway,
                              control.gateway.tenants.issue(tenant_id,actor),
                              model_master_key,gateway_runtime=gateway_runtime)
                    if action in ('PREPARE_RESULT_RECOVERY','REVIEW_RESULT_RECOVERY','ACCEPT_RESULT_RECOVERY','RESULT_RECOVERY_STATUS'):
                        from task_center_mcp_result_recovery import ResultRecoveryMCP
                        names={'PREPARE_RESULT_RECOVERY':'task_prepare_result_recovery','REVIEW_RESULT_RECOVERY':'task_review_result_recovery','ACCEPT_RESULT_RECOVERY':'task_accept_result_recovery','RESULT_RECOVERY_STATUS':'task_result_recovery_status'}
                        binding=next((r for r in mcp_dispatch_config.get('recovery_bindings',[]) if mcp_dispatch_config['enabled'] and r['tenant_id']==tenant_id and r['principal_id']==actor and r['task_id']==value.get('task_id') and r['attempt_id']==value.get('attempt_id')),None)
                        if binding is None:raise ValueError('RECOVERY_HOST_BINDING_REQUIRED')
                        result=ResultRecoveryMCP(control,binding).call(names[action],value)
                    elif action=='UPSERT_PROVIDER':
                        result=control.upsert_provider(value['config'],value.get('secret'))
                    elif action=='TEST_PROVIDER_CONNECTION':
                        if not provider_connection_test_enabled:
                            raise ValueError('PROVIDER_CONNECTION_TEST_DISABLED')
                        credential=value.get('credential')
                        if not credential:
                            credential,_,_=saved_credential(control,
                              model_master_key,value['platform'],
                              value.get('connection_name'))
                        tested=test_connection(value['platform'],credential)
                        tested['test_receipt']=issue_receipt(model_master_key,
                          tenant_id,value['platform'],credential,
                          tested['models'])
                        result=tested
                    elif action=='SAVE_PROVIDER_ONBOARDING':
                        credential=value.get('credential')
                        if not credential:
                            credential,_,_=saved_credential(control,
                              model_master_key,value['platform'],
                              value.get('connection_name'))
                        result=save_onboarding(control,model_master_key,
                          value['platform'],value.get('connection_name'),
                          credential,value['model_id'],
                          value['test_receipt'],value.get('call_receipt'))
                    elif action=='TEST_PROVIDER_MODEL':
                        if not provider_connection_test_enabled:
                            raise ValueError('PROVIDER_CONNECTION_TEST_DISABLED')
                        credential=value.get('credential')
                        if not credential:
                            credential,_,_=saved_credential(control,
                              model_master_key,value['platform'],
                              value.get('connection_name'))
                        result=test_model(control,model_master_key,tenant_id,
                          value['platform'],credential,value['model_id'],
                          value['test_receipt'],value.get('confirm_paid_test') is True)
                    elif action=='UPSERT_CONNECTION':
                        result=ConnectionManager(control.gateway,control.context,
                          model_master_key).upsert(value['config'],value.get('credential'))
                    elif action=='BEGIN_OAUTH':
                        result=ConnectionManager(control.gateway,control.context,
                          model_master_key).begin_oauth(value['connection_id'])
                    elif action=='COMPLETE_OAUTH':
                        if not outbound_enabled:raise ValueError('REAL_OUTBOUND_DISABLED')
                        result=ConnectionManager(control.gateway,control.context,
                          model_master_key).complete_oauth(value['connection_id'],
                          value['flow_id'],value['state'],value['code'],
                          value['issuer'],value['redirect_uri'])
                    elif action=='REFRESH_OAUTH':
                        if not outbound_enabled:raise ValueError('REAL_OUTBOUND_DISABLED')
                        result=ConnectionManager(control.gateway,control.context,
                          model_master_key).refresh(value['connection_id'])
                    elif action=='REVOKE_CONNECTION':
                        result=ConnectionManager(control.gateway,control.context,
                          model_master_key).revoke(value['connection_id'])
                    elif action=='SET_OPENAI_CHANNEL_PREFERENCE':
                        result=ConnectionManager(control.gateway,control.context,
                          model_master_key).set_openai_channel_preference(
                            value['preference'],value.get('api_connection_id'),
                            value.get('oauth_connection_id'),
                            value.get('expected_version'))
                    elif action=='DISABLE_PROVIDER':
                        result=control.disable_provider(value['provider_id'])
                    elif action=='UPSERT_MODEL':result=control.upsert_model(value['config'])
                    elif action=='CREATE_ROLE':result=control.create_role(value['config'])
                    elif action=='CONFIGURE_INSTANCE':result=control.configure_instance(
                        value['instance_id'],value['role_id'],
                        value['role_version'],value['desired_state'])
                    elif action=='BIND_SKILL':result=control.bind_skill(value['role_id'],value['role_version'],value['skill_id'],value['skill_version'],value['review_sha256'],value['status'])
                    elif action=='REGISTER_SKILL':result=control.register_skill(
                        value['skill_id'],value['skill_version'],value['content'],
                        value['review_sha256'])
                    elif action=='REVOKE_SKILL':result=control.revoke_skill(
                        value['skill_id'],value['skill_version'])
                    elif action=='SET_RUNTIME_LIMITS':result=control.set_runtime_limits(
                        value['provider_id'],value['tpm_limit'],
                        value['max_output_tokens'],value.get('tenant_budget'),
                        value.get('task_budget'))
                    elif action=='SET_QUOTA_STATUS':result=control.set_quota_status(
                        value['provider_id'],value['quota_state'],
                        value['quota_source'],value.get('verified_at'),
                        value.get('unavailable_reason'))
                    elif action=='REGISTER_DEVELOPMENT_CONTRACT':
                        if set(value)!={'task_id'}:raise ValueError('EXACT_DEVELOPMENT_REGISTRATION_ARGUMENTS_REQUIRED')
                        if mcp_development_host is None:raise ValueError('HOLD_TRUSTED_DEVELOPMENT_CONTRACT_UNAVAILABLE')
                        result=mcp_development_host.register_contract(control,value['task_id'])
                    elif action=='RECORD_EXISTING_TASK_ADMISSION':
                        from task_center_admission import record_existing_admission
                        result=record_existing_admission(control,value)
                    elif action=='TASK_ADMISSION_STATUS':
                        from task_center_admission import admission_status
                        result=admission_status(control,value)
                    elif action=='REGISTER_GRAPH':
                        result=control.gateway.register_graph(control.context,value['graph'])
                    elif action=='CREATE_PROJECT_TASK':
                        fields=value['task']
                        required={'project_id','task_id','board_id','goal',
                          'deliverables','acceptance','dependencies','priority',
                          'owner','delivery_stage','feature_unit','scope',
                          'asset_version'}
                        if not isinstance(fields,dict) or set(fields)!=required:
                            raise ValueError('EXACT_PROJECT_TASK_REQUIRED')
                        seed=canonical(fields)
                        digest=hashlib.sha256(seed.encode('utf-8')).hexdigest()
                        graph={'graph_id':'graph-'+digest[:24],
                          'tenant_id':tenant_id,'project_id':fields['project_id'],
                          'graph_version':'v1-'+digest[:12],'tasks':[{
                          'task_id':fields['task_id'],'node_id':'node-'+digest[:12],
                          'stage':'TEST_ONLY_EXECUTION','owner':fields['owner'],
                          'entry':'model-scheduler-runtime','checkpoint_sha256':
                          hashlib.sha256(b'{}').hexdigest(),'spec_sha256':digest,
                          'input_version':'v1','output_version':'v1',
                          'priority':fields['priority'],'preemptible':True,
                          'module_id':'xuanjun.scheduler.kernel',
                          'resources':['fake:'+fields['task_id']],
                          'dependencies':fields['dependencies'],
                          'board_id':fields['board_id'],
                          'completion_evidence':fields['acceptance']} ]}
                        # Validate every post-registration business field before
                        # the canonical graph write.  A rejected unit therefore
                        # leaves no half-created graph/task.
                        unit={'task_id':fields['task_id'],
                          'delivery_stage':fields['delivery_stage'],
                          'feature_unit':fields['feature_unit'],
                          'goal':fields['goal'],'scope':fields['scope'],
                          'acceptance':fields['acceptance'],
                          'dependencies':fields['dependencies'] or ['NONE'],
                          'asset_version':fields['asset_version'],
                          'responsible_party':fields['owner']}
                        ExecutionPolicyGateway.validate_unit_input(unit)
                        if (not fields['deliverables'] or not fields['acceptance']):
                            raise ValueError('TASK_SPEC_ARRAYS_REQUIRED')
                        result=control.gateway.register_graph(control.context,graph)
                        control.record_task_spec(fields['task_id'],fields['goal'],
                          fields['deliverables'],fields['acceptance'])
                        policy=ExecutionPolicyGateway(control.gateway,
                          control.context)
                        policy.record_unit(unit)
                        result['graph_id']=graph['graph_id']
                    elif action=='START_TEST_ONLY_TASK':
                        ExecutionPolicyGateway(control.gateway,
                          control.context).require_dispatch_ready(value['task_id'])
                        fence=Fence(supervisor,db_path+'.test-only-locks')
                        try:
                            executor=TestOnlyExecutor(control.gateway,fence,
                                                      control.context)
                            result=executor.start(value['task_id'],
                              value['attempt_id'],
                              control.gateway.canonical_resources(
                                value['task_id']),__import__('time').time()+600)
                        finally:fence.close()
                    elif action=='ASSIGN_ROLE':
                        ExecutionPolicyGateway(control.gateway,
                          control.context).require_dispatch_ready(value['task_id'])
                        result=control.assign(value['task_id'],value['role_id'],
                          value['role_version'],value['principal_id'],
                          bool(value.get('allow_paid',False)))
                    elif action=='QUEUE_REQUEST':
                        ExecutionPolicyGateway(control.gateway,
                          control.context).require_dispatch_ready(value['task_id'])
                        result=control.queue_request(value['task_id'],
                          value['role_id'],value['messages'],
                          value['idempotency_key'],value.get('max_output_tokens'),
                          value.get('connection_id'))
                    elif action in ('REPORT_TEST_ONLY_PROGRESS',
                                     'SAVE_TEST_ONLY_CHECKPOINT'):
                        task=supervisor._task(value['task_id'])
                        assigned=supervisor.db.execute('''SELECT 1 FROM
                          model_assignments WHERE tenant_id=? AND task_id=? AND
                          attempt_id=? AND principal_id=?''',(tenant_id,
                          value['task_id'],task['attempt_id'],actor)).fetchone()
                        if assigned is None:
                            raise ValueError('CURRENT_ASSIGNED_ACTOR_REQUIRED')
                        if action=='REPORT_TEST_ONLY_PROGRESS':
                            fence=Fence(supervisor,db_path+'.test-only-locks')
                            try:result=TestOnlyExecutor(control.gateway,fence,
                              control.context).progress(value['task_id'],
                              task['attempt_id'],value['event_id'],
                              value['evidence_ref'])
                            finally:fence.close()
                        else:
                            result=control.gateway.save_checkpoint(
                              control.context,value['task_id'],task['attempt_id'],
                              value['checkpoint_id'],value['payload'],
                              value['inflight'],value['effects_state'],
                              control.gateway.canonical_resources(
                                value['task_id']))
                    elif action=='CANCEL_REQUEST':
                        result=control.request_cancel(value['request_id'])
                    elif action=='RECONCILE_REQUEST':
                        result=control.reconcile_request(
                          value['request_id'],value['provider_receipt'],
                          expected_task_id=value['task_id'],
                          expected_attempt_id=value['attempt_id'],
                          expected_project_id=value['project_id'])
                    elif action=='REGISTER_BENCHMARK':
                        result=control.register_benchmark_suite(
                          value['suite_version'],value['cases'])
                    elif action=='RUN_BENCHMARK':
                        if not outbound_enabled:raise ValueError('REAL_OUTBOUND_DISABLED')
                        result=control.run_benchmark(value['provider_id'],
                          value['model_id'],value['suite_version'],
                          allow_paid=bool(value.get('allow_paid',False)))
                    elif action=='RUN_SCHEDULER_ONCE':
                        if not outbound_enabled:raise ValueError('REAL_OUTBOUND_DISABLED')
                        from task_center_mcp_service import MCPWorkerAdmission
                        result=ModelScheduler(control,admission=MCPWorkerAdmission(
                          handoff_host.role_contract if handoff_host is not None else None,
                          mcp_dispatch_config)).run_once()
                    elif action=='CREATE_CODEX_INTENT':
                        codex_context=dict(value['context'])
                        preference=control.projection().get(
                          'openai_channel_preference',{})
                        if preference.get('selected_preference') in (
                                'API_FIRST','SUBSCRIPTION_OAUTH_FIRST'):
                            resolved=ConnectionManager(control.gateway,
                              control.context,model_master_key
                              ).resolve_openai_channel()
                            supplied_connection=codex_context.get('connection_id')
                            supplied_provider=codex_context.get('provider_id')
                            if (supplied_connection not in (None,
                                  resolved['connection_id']) or
                                supplied_provider not in (None,
                                  resolved['provider_id'])):
                                raise ValueError(
                                  'OPENAI_CHANNEL_PREFERENCE_MISMATCH')
                            codex_context['connection_id']=resolved['connection_id']
                            codex_context['provider_id']=resolved['provider_id']
                        result=CodexExecutionControl(control.gateway,
                          control.context).create_intent(value['task_id'],
                          value['transport_kind'],value['idempotency_key'],
                          codex_context)
                    elif action=='CANCEL_CODEX_INTENT':
                        result=CodexExecutionControl(control.gateway,
                          control.context).cancel(value['intent_id'])
                    elif action=='RECONCILE_CODEX_RESTART':
                        result=CodexExecutionControl(control.gateway,
                          control.context).reconcile_restart()
                    elif action=='RUN_CODEX_ADAPTER_ONCE':
                        if not outbound_enabled:raise ValueError('REAL_OUTBOUND_DISABLED')
                        result=CodexExecutionControl(control.gateway,
                          control.context).dispatch_once(codex_transports)
                    elif action=='RUN_CODEX_CANCEL_ONCE':
                        if not outbound_enabled:raise ValueError('REAL_OUTBOUND_DISABLED')
                        result=CodexExecutionControl(control.gateway,
                          control.context).dispatch_cancel_once(codex_transports)
                    elif action=='SUBMIT_CANDIDATE':
                        if value['submitted_by']!=actor:
                            raise ValueError('AUTHENTICATED_EXECUTOR_REQUIRED')
                        result=control.submit_candidate(value['task_id'],
                          value['artifact_sha256'],value['checklist_sha256'],
                          value['submitted_by'])
                    elif action=='REGISTER_CHECKLIST':
                        result=control.register_checklist(value['task_id'],
                          value['items'],actor or control.context['principal_id'])
                    elif action=='REVIEW_CANDIDATE':
                        if value['reviewer']!=actor:
                            raise ValueError('AUTHENTICATED_REVIEWER_REQUIRED')
                        result=control.review_candidate(value['candidate_id'],
                          value['reviewer'],value['findings'],
                          bool(value['passed']),value.get('review_kind','QA'))
                    elif action=='ACCEPT_CANDIDATE':
                        if value['acceptor']!=actor:
                            raise ValueError('AUTHENTICATED_ACCEPTOR_REQUIRED')
                        candidate=control.validate_accept_candidate(
                          value['candidate_id'],value['acceptor'])
                        fence=Fence(supervisor,db_path+'.test-only-locks')
                        try:
                            task=supervisor._task(candidate['task_id'])
                            if (task['state']=='SUCCESS' and
                                    task['authority_state']=='REVOKED'):
                                terminal={'state':'SUCCESS','recovered':True}
                            else:
                                terminal=TestOnlyExecutor(control.gateway,fence,
                                  control.context).complete_success(
                                  candidate['task_id'],candidate['attempt_id'],
                                  candidate['artifact_sha256'],
                                  json.loads(task['completion_json']))
                        finally:fence.close()
                        result=control.accept_candidate(value['candidate_id'],
                          value['acceptor'])
                        result['canonical_task_state']=terminal['state']
                    elif action=='SET_MODULE':
                        result=control.set_module(value['module_id'],
                          value['version'],bool(value['enabled']))
                    elif action=='RECORD_PREFLIGHT':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).record_preflight(value['task_id'],
                          value['checked'],value['outcome'],value.get('reused_asset'),
                          value.get('reused_version'),bool(value['need_new']),
                          value['reason'],value['evidence_ref'],
                          query_ids=value.get('query_ids'))
                    elif action=='RECORD_ASSET_QUERY':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).record_asset_query(value['task_id'],
                          value['query_id'],value['source_kind'],
                          value['source_version'],value['query'],
                          value['result_digest'])
                    elif action=='QUERY_CANONICAL_ASSET':
                        policy=ExecutionPolicyGateway(control.gateway,
                          control.context)
                        asset_key=value['asset_key'];version=value['source_version']
                        row=supervisor.db.execute('''SELECT content_json FROM
                          canonical_asset_registry WHERE tenant_id=? AND
                          asset_key=? AND source_version=?''',(tenant_id,
                          asset_key,version)).fetchone()
                        observed=(json.loads(row['content_json']) if row else
                                  {'matches':[]})
                        query={'lookup':{'asset_key':asset_key},
                          'observed_result':observed,
                          'evidence_ref':'canonical-db://%s@%s'%(asset_key,version)}
                        digest=hashlib.sha256(canonical(observed).encode()).hexdigest()
                        result=policy.record_asset_query(value['task_id'],
                          value['query_id'],'CANONICAL_DB',version,query,digest)
                    elif action=='UPSERT_CANONICAL_ASSET':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).upsert_canonical_asset(
                          value['asset_key'],value['source_version'],
                          value['content'])
                    elif action=='RECORD_DISPATCH_PREFLIGHT':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).record_dispatch_preflight(
                          value['task_id'],value['asset_version'],
                          value['query_ids'],value['outcome'],
                          value['reuse_reason'])
                    elif action=='GRANT_APPROVAL_ROLE':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).grant_approval_role(value['task_id'],
                          value['principal_id'],value['approval_kind'],
                          value['valid_until'])
                    elif action=='ADD_TEST_AUTHORIZATION':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).add_authorization(
                          value['authorization_id'],value['task_id'],
                          value['asset_version'],value['writer_principal'],
                          value['source_kind'],value['scopes'],
                          bool(value['read_only']),
                          value['valid_from'],value['valid_until'],
                          value['evidence_ref'])
                    elif action=='PROPOSE_SCOPE_CHANGE':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).propose_change(value['change_id'],
                          value['task_id'],value['base_asset_version'],
                          value['new_scope'],value['reason'])
                    elif action=='REVIEW_SCOPE_CHANGE':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).review_change(value['change_id'],
                          value['reviewer'],bool(value['approved']),
                          value['evidence_ref'])
                    elif action=='REQUEST_ACTION':
                        result=ExecutionPolicyGateway(control.gateway,
                          control.context).request_action(value['request'])
                    else:raise ValueError('UNKNOWN_ADMIN_ACTION')
                finally:supervisor.close()
                self._send(200,_json_bytes(result),'application/json; charset=utf-8')
            except Exception as exc:
                self._send(400,_json_bytes({'error':type(exc).__name__,
                  'detail':str(exc)}),'application/json; charset=utf-8')

        def _delivery_admin_allowed(self):
            # Scope this tenant binding to the new surfaces; preserve legacy behavior.
            if session_store is not None:
                if session_store.tenant_id != tenant_id:return False
                session=self._session()
                return bool(session is not None and session.get('tenant_id')==tenant_id and
                            'TASK_CENTER_ADMIN' in session.get('roles',[]))
            return self._admin_allowed()

        def _admin_allowed(self):
            session=self._session()
            if session is not None:
                return 'TASK_CENTER_ADMIN' in session['roles']
            if session_store is not None:return False
            supplied=self.headers.get('X-Test-Admin-Token')
            return (admin_token is not None and supplied is not None and
                    __import__('hmac').compare_digest(admin_token,supplied))

        def _actor_principal(self):
            session=self._session()
            if session is not None:return session['principal_id']
            if session_store is not None:return None
            supplied=self.headers.get('X-Test-Actor-Token')
            if supplied is None:return None
            for token,actor in actor_tokens.items():
                if __import__('hmac').compare_digest(token,supplied):
                    return actor
            return None

        def _session_token(self):
            if session_store is None:return None
            cookie=SimpleCookie();cookie.load(self.headers.get('Cookie',''))
            item=cookie.get(session_store.COOKIE)
            return item.value if item is not None else None

        def _mcp_post(self,path):
            if mcp_auth_store is None or model_master_key is None:
                self._send(404,b'not found\n','text/plain; charset=utf-8');return
            if path=='/mcp' and not self.headers.get('Authorization'):
                # Challenge before decoding an unauthenticated probe.  Close
                # the upstream connection because its body remains unread.
                self.close_connection=True
                self._mcp_diagnostic('MCP_AUTHENTICATE','MCP_AUTH_REQUIRED')
                self._mcp_challenge('task:read',close=True);return
            rejection_stage=('DCR_REGISTER' if path=='/oauth/register' else
              'TOKEN' if path=='/oauth/token' else 'MCP_BODY')
            try:
                raw=self._read_bounded_body()
                if path=='/oauth/register':
                    value=json.loads(raw.decode('utf-8'))
                    result=mcp_auth_store.register(value)
                    self._send(201,_json_bytes(result),
                      'application/json; charset=utf-8');return
                if path=='/oauth/token':
                    parsed=__import__('urllib.parse').parse.parse_qs(
                      raw.decode('utf-8'),keep_blank_values=True)
                    params={key:values[-1] for key,values in parsed.items()}
                    result=mcp_auth_store.exchange(params)
                    self._send(200,_json_bytes(result),
                      'application/json; charset=utf-8');return
                value=json.loads(raw.decode('utf-8'))
                if not isinstance(value,dict):
                    raise ValueError('JSON_OBJECT_REQUIRED')
                rejection_stage='MCP_PROTOCOL'
                method=value.get('method')
                if value.get('params') is not None and not isinstance(value['params'],dict):
                    raise ValueError('JSON_OBJECT_REQUIRED')
                scope=('task:submit' if method=='tools/call' and
                  (value.get('params') or {}).get('name') in WRITE_TOOLS
                  else 'task:read')
                authorization=self.headers.get('Authorization')
                rejection_stage='MCP_AUTHENTICATE'
                identity=mcp_auth_store.authenticate(authorization,scope)
                if identity is None:
                    self._mcp_diagnostic(rejection_stage,'MCP_AUTH_REQUIRED')
                    self._mcp_challenge(scope);return
                rejection_stage='MCP_SERVICE_BINDING'
                service=MCPTaskService(db_path,authority_key,tenant_id,
                  model_master_key,identity['principal_id'],identity['project_id'],
                  execution_enabled=mcp_model_worker_enabled,gateway_runtime=gateway_runtime,
                  write_admission=(mcp_auth_store.bind_write_admission(authorization,identity)
                    if scope=='task:submit' else None))
                if method=='tools/call' and (value.get('params') or {}).get('name')=='task_submit':
                    import secrets
                    self._mcp_request_ref=secrets.token_hex(16)
                rejection_stage=('MCP_TASK_SUBMIT' if method=='tools/call' and
                  (value.get('params') or {}).get('name')=='task_submit'
                  else 'MCP_TOOL_CALL')
                result=dispatch_rpc(service,identity,mcp_dispatch_config,value,
                                    mcp_model_worker_enabled,mcp_development_host,
                                    handoff_host.role_contract if handoff_host is not None else None,
                                    acceptance_host=handoff_host,claim_host=mcp_claim_host)
                if value.get('id') is None:
                    self._send(202,b'','application/json; charset=utf-8');return
                self._send(200,_json_bytes(result),
                  'application/json; charset=utf-8')
            except (ValueError,TypeError,UnicodeDecodeError,
                    json.JSONDecodeError) as exc:
                self._mcp_post_rejection(path,exc,rejection_stage)
            except Exception:
                self.close_connection=True
                self._mcp_diagnostic(rejection_stage,'INTERNAL_ERROR')
                sys.stderr.write('task-center-app: reject stage=INTERNAL '
                  'code=INTERNAL_ERROR\n')
                self._send(500,_json_bytes({'error':'server_error',
                  'error_description':'INTERNAL_ERROR'}),
                  'application/json; charset=utf-8')

        def _host_allowed(self):
            supplied=self.headers.get('Host','')
            if external_host is not None:
                return supplied.lower() == external_host.lower()
            allowed={'127.0.0.1:%d'%self.server.server_port,
                     'localhost:%d'%self.server.server_port,
                     '[::1]:%d'%self.server.server_port}
            return supplied in allowed

        def _origin_allowed(self):
            origin=self.headers.get('Origin')
            if external_origin is not None:
                return origin == external_origin
            if origin is None:return True
            supplied=self.headers.get('Host','')
            return origin=='http://'+supplied

        def _route_path(self):
            raw=self.path.split('?',1)[0]
            # RFC 8414 section 3.1 inserts a path-bearing issuer after the
            # well-known prefix.  Keep the historical below-base alias for
            # compatibility, while also exposing the standards-derived path
            # used by remote MCP clients.
            issuer_path=(base_path[:-1] if base_path!='/' else '')
            if raw=='/.well-known/oauth-authorization-server'+issuer_path:
                return '/.well-known/oauth-authorization-server'
            if base_path == '/':return raw
            prefix=base_path[:-1]
            if raw == prefix:return '/'
            if not raw.startswith(base_path):return None
            return '/'+raw[len(base_path):]

        def _external_path(self, path):
            return ((base_path[:-1] if base_path != '/' else '') + path)

        def _secure_cookie(self):
            return 'Secure; ' if external_origin is not None else ''

        def _session(self):
            return (session_store.get(self._session_token())
                    if session_store is not None else None)

        def _login(self):
            if identity_provider is None or session_store is None:
                self._send(503,_json_bytes({'error':'LOGIN_NOT_CONFIGURED'}),
                  'application/json; charset=utf-8');return
            try:
                length=int(self.headers.get('Content-Length','0'))
                if length<2 or length>8192:raise ValueError('BODY_LIMIT')
                value=json.loads(self.rfile.read(length).decode('utf-8'))
                if set(value)!={'username','password'}:raise ValueError('EXACT_LOGIN_REQUIRED')
                guarded_login=getattr(identity_provider,'guarded_login',None)
                if callable(guarded_login):
                    identity,(token,csrf,expires)=guarded_login(
                        session_store,value['username'],value['password'])
                else:
                    identity=identity_provider.verify(value['username'],value['password'])
                    if identity is None:raise ValueError('INVALID_CREDENTIALS')
                    token,csrf,expires=session_store.create(identity)
                self._send(200,_json_bytes({'state':'AUTHENTICATED',
                  'principal_id':identity['principal_id'],'roles':identity['roles'],
                  'csrf_token':csrf,'expires_at':expires}),
                  'application/json; charset=utf-8', [('Set-Cookie',
                  '%s=%s; Path=%s; HttpOnly; SameSite=Strict; %sMax-Age=%d'%(
                  session_store.COOKIE,token,base_path,self._secure_cookie(),session_store.ttl_seconds)),
                  ('Set-Cookie','%s=%s; Path=%s; SameSite=Strict; %sMax-Age=%d'%(
                  session_store.CSRF_COOKIE,csrf,base_path,self._secure_cookie(),session_store.ttl_seconds))])
            except Exception as exc:
                self._send(401,_json_bytes({'error':type(exc).__name__,
                  'detail':str(exc)}),'application/json; charset=utf-8')

        def _model_control(self,authority=None):
            if model_master_key is None:raise ValueError('MODEL_ADMIN_DISABLED')
            if authority is None:
                authority=TestTenantAuthority(authority_key)
                session=self._session()
                current=session['principal_id'] if session is not None else principal_id
                context=authority.issue(tenant_id,'admin:'+current)
            else:
                context=authority.context
            supervisor=Supervisor(db_path)
            try:
                gateway=GatewayKernel(supervisor,authority)
                return supervisor,ModelControl(gateway,context,model_master_key,gateway_runtime=gateway_runtime)
            except Exception:
                supervisor.close()
                raise

    return TaskCenterHandler


def make_server(db_path, authority_key, tenant_id, principal_id,
                host='127.0.0.1', port=8765, model_master_key=None,
                admin_token=None, actor_tokens=None,codex_transports=None,
                identity_provider=None,session_store=None,
                outbound_enabled=True,provider_connection_test_enabled=False,
                external_origin=None,base_path='/',mcp_enabled=False,
                mcp_model_worker_enabled=False,mcp_worker_adapters=None,
                mcp_dispatch_config=None,mcp_development_host=None,correction_observer_interval=None,delivery_ledger_reader=None,handoff_host=None,ledger_bridge=None,mcp_claim_host=None,gateway_runtime=None,handoff_binding_projection_enabled=False,mcp_oauth_redirect_uris=()):
    if correction_observer_interval is not None and (type(correction_observer_interval) is not int or correction_observer_interval not in (180,300)):
        raise ValueError('CORRECTION_INTERVAL_180_OR_300_REQUIRED')
    if mcp_claim_host is not None:
        from task_center_mcp_claim import ClaimHost
        if not isinstance(mcp_claim_host,ClaimHost) or not mcp_enabled:
            raise ValueError('TRUSTED_CLAIM_HOST_REQUIRES_MCP')
        if any(row['tenant_id']!=tenant_id for row in mcp_claim_host.bindings):
            raise ValueError('CLAIM_HOST_TENANT_MISMATCH')
    if mcp_development_host is not None:
        from task_center_mcp_development import DevelopmentHost
        if not isinstance(mcp_development_host,DevelopmentHost) or not mcp_enabled:
            raise ValueError('TRUSTED_DEVELOPMENT_HOST_REQUIRES_MCP')
        if any(row['tenant_id']!=tenant_id for row in mcp_development_host.bindings):
            raise ValueError('DEVELOPMENT_HOST_TENANT_MISMATCH')
    mcp_dispatch_config=validate_dispatch_config(mcp_dispatch_config)
    if any(row['tenant_id']!=tenant_id for row in mcp_dispatch_config['bindings']+mcp_dispatch_config.get('recovery_bindings',[])):
        raise ValueError('MCP_DISPATCH_HOST_TENANT_MISMATCH')
    if mcp_dispatch_config['enabled'] and not mcp_enabled:
        raise ValueError('MCP_DISPATCH_REQUIRES_AUTHENTICATED_MCP')
    if host not in ('127.0.0.1', 'localhost', '::1'):
        raise ValueError('LOOPBACK_HOST_REQUIRED')
    if not os.path.isfile(db_path):
        raise ValueError('CANONICAL_SQLITE_REQUIRED')
    if mcp_model_worker_enabled and not mcp_enabled:
        raise ValueError('MCP_WORKER_REQUIRES_MCP')
    # Schema initialization is an explicit startup phase.  GET handlers remain
    # pure read-only and never migrate or create tables.
    if model_master_key is not None:
        supervisor=Supervisor(db_path)
        try:
            authority=TestTenantAuthority(authority_key)
            gateway=GatewayKernel(supervisor,authority)
            ModelControl(gateway,authority.issue(tenant_id,
              'admin:'+principal_id),model_master_key,gateway_runtime=gateway_runtime)
            ensure_onboarding_schema(supervisor.db)
            ConnectionManager(gateway,authority.issue(tenant_id,
              'admin:'+principal_id),model_master_key)
            CodexExecutionControl(gateway,authority.issue(tenant_id,
              'admin:'+principal_id))
        finally:supervisor.close()
    mcp_auth_store=None;mcp_service_lease=None;server=None
    if mcp_enabled:
        if identity_provider is None or session_store is None or external_origin is None:
            raise ValueError('MCP_SESSION_AND_HTTPS_REQUIRED')
        def mcp_connect():
            db=sqlite3.connect(os.path.realpath(db_path),timeout=5)
            db.row_factory=sqlite3.Row;return db
        normalized_base=_normalize_base_path(base_path)
        issuer=external_origin+(normalized_base[:-1] if normalized_base!='/' else '')
        resource=external_origin+(normalized_base if normalized_base!='/' else '/')+'mcp'
        mcp_auth_store=MCPAuthorizationStore(mcp_connect,tenant_id,issuer,resource,
            current_formal_session=getattr(session_store,'is_current_formal_session',None),
            trusted_redirect_uris=mcp_oauth_redirect_uris,
            authorization_identity=(mcp_development_host.oauth_identity if mcp_development_host is not None else None))
        mcp_db=mcp_connect()
        try:ensure_mcp_task_schema(mcp_db)
        finally:mcp_db.close()
        # Existing-binding validation opens the ledger read-only, so it runs
        # only after the explicit schema-initialization phases above have
        # created every registry table the service itself owns
        # (model_catalog, role_templates, service_connections,
        # mcp_task_bindings).  A legitimately constructed FORMAL target starts
        # without those tables; checking first made the tables-missing branch
        # fire on every fresh --db switch before the service could initialize
        # them.  Enabled dispatch already requires mcp_enabled above, and a
        # disabled config returns immediately, so this placement preserves
        # every prior gate.
        check_existing_bindings(db_path,mcp_dispatch_config)
        # The lease is held across listener bind, recovery and the full service
        # lifetime.  It protects the ledger even on a different TCP port.
        mcp_service_lease=MCPServiceLease(os.path.realpath(db_path)+
                                          '.mcp-service.lock')
    try:
        handler = build_handler(os.path.realpath(db_path), authority_key,
                                tenant_id, principal_id, model_master_key,
                                admin_token, actor_tokens,codex_transports,
                                identity_provider,session_store,outbound_enabled,
                                provider_connection_test_enabled,
                                external_origin,base_path,mcp_auth_store,
                                mcp_model_worker_enabled,mcp_dispatch_config,mcp_development_host,delivery_ledger_reader,handoff_host,ledger_bridge,mcp_claim_host,gateway_runtime,handoff_binding_projection_enabled)
        server=TaskCenterHTTPServer((host, port), handler)
        server.mcp_service_lease=mcp_service_lease;mcp_service_lease=None
        server.correction_observer=None
        if correction_observer_interval is not None:
            from task_supervisor_runtime import CorrectionObserver
            server.correction_observer=CorrectionObserver(db_path,correction_observer_interval)
        server.codex_worker=None;server.mcp_worker=None
        if mcp_enabled:
            # Bind first while holding the unique ledger lease.  Only then is
            # it safe to revoke a prior process's unstarted fenced claim.
            recover_incomplete_mcp_starts(os.path.realpath(db_path),
                                          authority_key,tenant_id)
        if codex_transports:
            server.codex_worker=CodexWorkerLoop(os.path.realpath(db_path),
              authority_key,tenant_id,codex_transports);server.codex_worker.start()
        if mcp_model_worker_enabled:
            server.mcp_worker=MCPModelWorkerLoop(os.path.realpath(db_path),
              authority_key,tenant_id,model_master_key,
              adapters=mcp_worker_adapters,
              role_contract=handoff_host.role_contract if handoff_host is not None else None,
              dispatch_config=mcp_dispatch_config,gateway_runtime=gateway_runtime);server.mcp_worker.start()
        return server
    except Exception:
        if server is not None:server.server_close()
        elif mcp_service_lease is not None:mcp_service_lease.close()
        raise


def main(argv=None, gateway_runtime=None, *, mcp_claim_host=None, mcp_development_host=None, execution_provider=None, delivery_ledger_reader=None,
         identity_provider=None, session_store=None, handoff_host=None, ledger_bridge=None, handoff_binding_projection_enabled=False, customer_source_identity=None):
    parser = argparse.ArgumentParser()
    parser.add_argument('--db', required=True)
    parser.add_argument('--customer-runtime-config-file')
    parser.add_argument('--customer-assets-directory', default=os.path.join(os.path.dirname(__file__), '..', 'deploy', 'pr122-customer-center', 'ui'))
    authority = parser.add_mutually_exclusive_group(required=True)
    authority.add_argument('--test-authority-key')
    authority.add_argument('--test-authority-key-file')
    parser.add_argument('--tenant', required=True)
    parser.add_argument('--principal', default='local-ui-viewer')
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--port', type=int, default=8765)
    parser.add_argument('--model-master-key-file')
    parser.add_argument('--admin-token-file')
    parser.add_argument('--actor-token-file')
    parser.add_argument('--codex-app-server-command-json')
    parser.add_argument('--test-identity-file')
    parser.add_argument('--session-ttl-seconds',type=int,default=1800)
    parser.add_argument('--allow-loopback-fixture-outbound',action='store_true')
    parser.add_argument('--allow-provider-connection-test',action='store_true')
    parser.add_argument('--external-origin')
    parser.add_argument('--base-path',default='/')
    parser.add_argument('--enable-mcp',action='store_true')
    parser.add_argument('--mcp-oauth-redirect-uri',action='append',default=[])
    parser.add_argument('--allow-mcp-model-outbound',action='store_true')
    parser.add_argument('--mcp-dispatch-config-file')
    parser.add_argument('--mcp-development-config-file')
    parser.add_argument('--correction-observer-interval',type=int,choices=(180,300))
    parser.add_argument('--delivery-ledger-root')
    parser.add_argument('--delivery-ledger-namespace')
    parser.add_argument('--delivery-ledger-writer')
    parser.add_argument('--delivery-observation-file')
    parser.add_argument('--delivery-observation-collector')
    parser.add_argument('--delivery-backup-observation-file')
    parser.add_argument('--delivery-backup-receipt-file')
    parser.add_argument('--handoff-backup-inventory-file')
    parser.add_argument('--handoff-candidate-lifecycle-root')
    args = parser.parse_args(argv)
    ledger_config=(args.delivery_ledger_root,args.delivery_ledger_namespace,args.delivery_ledger_writer)
    observation_config=(args.delivery_observation_file,args.delivery_observation_collector)
    if any(value is not None for value in observation_config):
        if not all(observation_config) or not all(ledger_config):
            parser.error('delivery observation file and collector require complete delivery ledger configuration')
    for value in (args.delivery_backup_observation_file,args.delivery_backup_receipt_file):
        if value is not None and (not value or not all(ledger_config)):
            parser.error('delivery backup observation requires complete delivery ledger configuration')
    if any(value is not None for value in ledger_config):
        if not all(ledger_config):
            parser.error('delivery ledger root, namespace and writer must be supplied together')
        if delivery_ledger_reader is not None:
            parser.error('delivery ledger reader and CLI configuration cannot be combined')
        from task_delivery_observer import MetadataReader
        observation_reader=None
        if all(observation_config):
            if args.delivery_observation_collector=='main-backup-observation-20261117':
                parser.error('backup observation must use the backup observation option')
            from task_delivery_observation import ApprovedObservationReader
            observation_reader=ApprovedObservationReader(*observation_config)
        backup_reader=None
        if args.delivery_backup_observation_file:
            from task_delivery_observation import ApprovedObservationReader
            backup_reader=ApprovedObservationReader(args.delivery_backup_observation_file,'main-backup-observation-20261117')
        local_backup_reader=None
        if args.delivery_backup_receipt_file:
            from task_delivery_backup_receipt import LocalBackupReceiptReader
            local_backup_reader=LocalBackupReceiptReader(args.delivery_backup_receipt_file)
        delivery_ledger_reader=MetadataReader(*ledger_config,tenant_id=args.tenant,observation_reader=observation_reader,backup_observation_reader=backup_reader,local_backup_reader=local_backup_reader)
    raw_key = (args.test_authority_key if args.test_authority_key is not None
               else _read_owned_secret_file(args.test_authority_key_file,
                                             'TEST_AUTHORITY_KEY').rstrip('\r\n'))
    if not raw_key:
        raise ValueError('VALID_TEST_AUTHORITY_KEY_REQUIRED')
    key = raw_key.encode('utf-8')
    model_key = (load_master_key(args.model_master_key_file)
                 if args.model_master_key_file else None)
    admin_token = None
    if args.admin_token_file:
        admin_token=_read_owned_secret_file(args.admin_token_file,
          'ADMIN_TOKEN').strip()
        if len(admin_token) < 16:raise ValueError('VALID_ADMIN_TOKEN_REQUIRED')
    actor_tokens={}
    if args.actor_token_file:
        configured=json.loads(_read_owned_secret_file(args.actor_token_file,
          'ACTOR_TOKEN'))
        if (not isinstance(configured,dict) or not configured or
                any(not isinstance(p,str) or not p or not isinstance(t,str)
                    or len(t)<16 for p,t in configured.items())):
            raise ValueError('VALID_ACTOR_TOKEN_MAP_REQUIRED')
        actor_tokens={token:principal for principal,token in configured.items()}
    codex_transports={}
    if args.codex_app_server_command_json:
        if not args.allow_loopback_fixture_outbound:
            raise ValueError('CODEX_TRANSPORT_REQUIRES_FIXTURE_OUTBOUND_FLAG')
        command=json.loads(args.codex_app_server_command_json)
        codex_transports['CODEX_APP_SERVER']=CodexAppServerTransport(command=command)
    if (identity_provider is None)!=(session_store is None):
        raise ValueError('HOST_IDENTITY_AND_SESSION_REQUIRED')
    host_identity_injected=identity_provider is not None
    if args.test_identity_file:
        if host_identity_injected:raise ValueError('SINGLE_AUTH_MODE_REQUIRED')
        identity_provider=FileTestIdentityProvider(args.test_identity_file)
        def connect():
            db=sqlite3.connect(os.path.realpath(args.db),timeout=5)
            db.row_factory=sqlite3.Row
            return db
        session_store=SessionStore(connect,args.tenant,args.session_ttl_seconds)
    if model_key is None and (admin_token is not None or identity_provider is not None):
        raise ValueError('MODEL_KEY_REQUIRED_FOR_ADMIN_ACCESS')
    if model_key is not None and admin_token is None and identity_provider is None:
        raise ValueError('ADMIN_TOKEN_OR_IDENTITY_REQUIRED')
    if identity_provider is not None and (admin_token is not None or actor_tokens):
        raise ValueError('SINGLE_AUTH_MODE_REQUIRED')
    if args.handoff_candidate_lifecycle_root is not None:
        from task_center_handoff_host import HandoffHost
        from task_center_handoff_ledger import HandoffLedgerBridge
        if type(handoff_host) is not HandoffHost:
            raise ValueError('HANDOFF_HOST_REQUIRED_FOR_LIFECYCLE_CONFIG')
        if ledger_bridge is not None and (type(ledger_bridge) is not HandoffLedgerBridge or ledger_bridge.host is not handoff_host):
            raise ValueError('HANDOFF_LEDGER_HOST_BINDING_REQUIRED')
        root=args.handoff_candidate_lifecycle_root
        if not os.path.isabs(root) or not os.path.isdir(os.path.join(root,'artifacts')):
            raise ValueError('EXISTING_CANDIDATE_LIFECYCLE_ROOT_REQUIRED')
        # Select only the host-owned artifact reader. No lifecycle apply,
        # identity grant or backup completeness is inferred from this path.
        handoff_host=HandoffHost(handoff_host.db,handoff_host.tenant_id,handoff_host.issuer,
            handoff_host.adapter,clock=handoff_host.clock,mcp_config=handoff_host.mcp_config,
            role_contract=handoff_host.role_contract,candidate_lifecycle_root=root)
        if ledger_bridge is not None:
            ledger_bridge=HandoffLedgerBridge(handoff_host,ledger_bridge.root,ledger_bridge.namespace,ledger_bridge.writer)
    if args.handoff_backup_inventory_file is not None:
        if handoff_host is None:raise ValueError('HANDOFF_HOST_REQUIRED_FOR_BACKUP_CONFIG')
        if ledger_bridge is not None:
            from task_center_handoff_ledger import HandoffLedgerBridge
            if type(ledger_bridge) is not HandoffLedgerBridge or ledger_bridge.host is not handoff_host:
                raise ValueError('HANDOFF_LEDGER_HOST_BINDING_REQUIRED')
        from task_center_backup_v1_migration import build_v1_host
        configured_host=build_v1_host(handoff_host,args.handoff_backup_inventory_file)
        if ledger_bridge is not None and configured_host is not handoff_host:
            # The original bridge must use the exact configured host instance.
            # Reconstruct only its existing immutable selectors, before serving.
            ledger_bridge=HandoffLedgerBridge(configured_host,ledger_bridge.root,ledger_bridge.namespace,ledger_bridge.writer)
        handoff_host=configured_host
    from task_center_mcp_development import load_host as load_development_host
    if mcp_development_host is None and args.mcp_development_config_file:
        mcp_development_host=load_development_host(args.mcp_development_config_file,execution_provider=execution_provider,db_path=args.db)
    if mcp_claim_host is None and mcp_development_host is not None:
        mcp_claim_host=getattr(mcp_development_host,'claim_host',None)
    server_factory = make_server
    if args.customer_runtime_config_file is not None:
        from scripts.task_center_pr122_mail_startup import load_b_server_factory
        server_factory = load_b_server_factory(args.customer_runtime_config_file,
            args.customer_assets_directory, customer_source_identity)
    server = server_factory(args.db, key, args.tenant, args.principal,
                         args.host, args.port, model_key, admin_token,
                         actor_tokens,codex_transports,identity_provider,
                         session_store,args.allow_loopback_fixture_outbound,
                         args.allow_provider_connection_test,
                         args.external_origin,args.base_path,args.enable_mcp,
                         args.allow_mcp_model_outbound,
                         mcp_dispatch_config=(load_dispatch_config(args.mcp_dispatch_config_file)
                           if args.mcp_dispatch_config_file else None),
                         mcp_development_host=mcp_development_host,
                         mcp_oauth_redirect_uris=args.mcp_oauth_redirect_uri,
                         mcp_claim_host=mcp_claim_host,
                         correction_observer_interval=args.correction_observer_interval,
                         delivery_ledger_reader=delivery_ledger_reader,
                         handoff_host=handoff_host,ledger_bridge=ledger_bridge,gateway_runtime=gateway_runtime,handoff_binding_projection_enabled=handoff_binding_projection_enabled)
    advertised_origin=(args.external_origin or
                       'http://%s:%d'%server.server_address)
    advertised_base=_normalize_base_path(args.base_path)
    receipt = {'state': 'STARTED', 'mode': 'TEST_ONLY',
               'url': advertised_origin+advertised_base,
               'db': os.path.realpath(args.db), 'tenant_id': args.tenant,
               'production_mutation_api': 'DISABLED',
               'test_only_admin_mutation_api': ('ENABLED' if model_key else
                                                'DISABLED'),
               'model_admin_api': ('TEST_ONLY_ENABLED' if model_key else
                                   'DISABLED'),
               'authentication': ('HOST_GUARDED_PROVENANCE' if callable(getattr(session_store,'is_current_formal_session',None))
                                  else 'HOST_INJECTED_IDENTITY' if host_identity_injected else
                                  'INJECTED_TEST_IDENTITY' if identity_provider else 'LEGACY_TEST_TOKEN'),
               'real_outbound': ('TEST_FIXTURE_ONLY' if
                                  args.allow_loopback_fixture_outbound else
                                  'DISABLED'),
               'provider_connection_test': ('ENABLED' if
                  args.allow_provider_connection_test else 'DISABLED'),
               'mcp': ('ENABLED' if args.enable_mcp else 'DISABLED'),
               'mcp_model_outbound': ('ENABLED_ZERO_SPEND_GATES' if
                  args.allow_mcp_model_outbound else 'DISABLED'),
               'production_status': 'NOT_IMPLEMENTED',
               'gateway_runtime':('HOST_INJECTED' if gateway_runtime is not None else 'NOT_CONNECTED')}
    print(json.dumps(receipt, ensure_ascii=False, sort_keys=True), flush=True)
    previous_term = signal.getsignal(signal.SIGTERM)
    signal.signal(signal.SIGTERM,
                  lambda _signum, _frame: (_ for _ in ()).throw(
                      KeyboardInterrupt()))
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        if getattr(server,'mcp_worker',None):server.mcp_worker.stop()
        if getattr(server,'codex_worker',None):server.codex_worker.stop()
        server.server_close()
        signal.signal(signal.SIGTERM, previous_term)
        print(json.dumps({'state': 'STOPPED', 'mode': 'TEST_ONLY'},
                         sort_keys=True), flush=True)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
