"""TEST_ONLY multi-provider model control on the canonical task ledger.

Provider/model/role/request rows are adapter metadata.  Task, attempt and
writer authority remain owned by the existing Supervisor.  No production
credentials or paid calls are admitted by this module.
"""
from __future__ import print_function

import hashlib
import hmac
import base64
import json
import math
import sqlite3
import time
import ipaddress
from urllib.parse import urlparse
import urllib.error
import urllib.request
import http.client
import socket
import ssl
from urllib.parse import urlsplit

from cryptography.fernet import Fernet, InvalidToken

from reusable_task_gateway import _text, _sha
from task_supervisor import UNKNOWN, canonical
from model_fallback import init_schema as gateway_schema, mark_request, run_controlled
from connection_management import (ConnectionManager,
                                   project_openai_channel_preference)


ADAPTERS = frozenset(('siliconflow', 'openai-compatible'))
PRICE_STATES = frozenset(('KNOWN_FREE', 'KNOWN_PAID', UNKNOWN))
PHASES = frozenset(('EXECUTOR', 'REVIEWER', 'ACCEPTOR'))
REQUEST_STATES = frozenset(('QUEUED', 'RUNNING', 'RETRY_WAIT', 'SUCCEEDED',
                            'FAILED', UNKNOWN, 'CANCELLED','HOLD'))
QUOTA_STATES = frozenset(('AVAILABLE', 'EXHAUSTED', UNKNOWN))
QUOTA_VERIFICATION_MAX_AGE_SECONDS = 3600
PROVIDER_RECEIPT_KEYS = frozenset((
    'schema','kind','tenant_id','request_id','task_id','attempt_id',
    'provider_id','provider_config_version','connection_id',
    'connection_config_version','credential_generation','credential_identity',
    'model_id','payload_sha256',
    'provider_request_id','authority_id','observed_at','expires_at','result'))


def issue_provider_reconciliation_receipt(master_key, body):
    """Sign a receipt produced by the trusted provider-query adapter.

    This primitive is intentionally not exposed by the admin HTTP or MCP
    surfaces.  Those surfaces may only consume a receipt returned by the
    controlled adapter that owns the model master key.
    """
    if not isinstance(body,dict) or set(body)!=PROVIDER_RECEIPT_KEYS:
        raise ValueError('EXACT_PROVIDER_RECONCILIATION_RECEIPT_REQUIRED')
    if (body['schema']!=1 or body['kind'] not in
            ('PROVIDER_QUOTA_AVAILABILITY','PROVIDER_RESULT_QUERY') or
            type(body['provider_config_version']) is not int or
            (body['connection_config_version'] is not None and
             type(body['connection_config_version']) is not int) or
            type(body['credential_generation']) is not int or
            body['credential_generation']<0 or
            type(body['observed_at']) not in (int,float) or
            type(body['expires_at']) not in (int,float) or
            body['expires_at']!=body['observed_at']+600 or
            any(not isinstance(body[key],str) or not body[key]
                for key in ('tenant_id','request_id','task_id','attempt_id',
                'provider_id','model_id','payload_sha256',
                'provider_request_id','authority_id','credential_identity')) or
            body['provider_request_id']==UNKNOWN):
        raise ValueError('VALID_PROVIDER_RECONCILIATION_RECEIPT_REQUIRED')
    _sha(body['payload_sha256'],'payload_sha256')
    _sha(body['credential_identity'],'credential_identity')
    if body['kind']=='PROVIDER_QUOTA_AVAILABILITY' and body['result'] is not None:
        raise ValueError('AVAILABILITY_RECEIPT_HAS_NO_RESULT')
    encoded=base64.urlsafe_b64encode(
        canonical(body).encode('utf-8')).decode('ascii').rstrip('=')
    signature=hmac.new(master_key,encoded.encode('ascii'),
                       hashlib.sha256).hexdigest()
    return encoded+'.'+signature


def verify_provider_reconciliation_receipt(master_key, token, now):
    if not isinstance(token,str) or len(token)>16384:
        raise ValueError('PROVIDER_RECONCILIATION_RECEIPT_INVALID')
    try:
        encoded,signature=token.split('.',1)
        expected=hmac.new(master_key,encoded.encode('ascii'),
                          hashlib.sha256).hexdigest()
        if not hmac.compare_digest(signature,expected):raise ValueError()
        padded=encoded+'='*((4-len(encoded)%4)%4)
        body=json.loads(base64.urlsafe_b64decode(
            padded.encode('ascii')).decode('utf-8'))
        # Reuse the exact-shape validator and compare the canonical token to
        # reject alternative encodings or extra fields.
        if issue_provider_reconciliation_receipt(master_key,body)!=token:
            raise ValueError()
    except Exception:
        raise ValueError('PROVIDER_RECONCILIATION_RECEIPT_INVALID')
    if (body['observed_at']>now+5 or now>=body['expires_at'] or
            now-body['observed_at']>600):
        raise ValueError('PROVIDER_RECONCILIATION_RECEIPT_EXPIRED')
    return body


def _number(value, name, minimum=0):
    if type(value) not in (int, float) or not math.isfinite(value) or value < minimum:
        raise ValueError('VALID_%s_REQUIRED' % name.upper())
    return value


def load_master_key(path):
    import os, stat as stat_module
    info = os.lstat(path)
    if (not stat_module.S_ISREG(info.st_mode) or info.st_nlink!=1 or
            info.st_uid!=os.getuid()):
        raise ValueError('OWNED_REGULAR_MASTER_KEY_FILE_REQUIRED')
    if info.st_mode & 0o077:
        raise ValueError('MASTER_KEY_FILE_MODE_0600_REQUIRED')
    with open(path, 'rb') as stream:
        raw = stream.read().strip()
    try:
        Fernet(raw)
    except Exception:
        raise ValueError('VALID_FERNET_MASTER_KEY_REQUIRED')
    return raw


class ProviderError(Exception):
    def __init__(self, kind, detail, retryable=False):
        Exception.__init__(self, kind)
        self.kind = kind
        self.detail = detail
        self.retryable = retryable


class OpenAICompatibleAdapter(object):
    adapter_type = 'openai-compatible'

    def __init__(self, opener=None):
        self.opener = opener

    def _pinned_open(self, parsed, body, headers, timeout, method='POST',
                     endpoint_path=None):
        """Resolve once, validate, then connect to that exact address.

        Keeping the TLS server name separate from the connected address closes
        the DNS-rebinding gap between policy validation and socket creation.
        """
        port=parsed.port or (443 if parsed.scheme=='https' else 80)
        try:addresses=socket.getaddrinfo(parsed.hostname,port,type=socket.SOCK_STREAM)
        except OSError as exc:raise ProviderError('DNS',type(exc).__name__,False)
        if not addresses:raise ProviderError('DNS','EMPTY_RESULT',False)
        vetted=[]
        for item in addresses:
            address=ipaddress.ip_address(item[4][0])
            if parsed.scheme=='https' and (address.is_private or address.is_loopback or
                    address.is_link_local or address.is_multicast or
                    address.is_reserved or address.is_unspecified):
                raise ProviderError('UNSAFE_DESTINATION','PRIVATE_DNS_RESULT',False)
            vetted.append(item)
        selected=vetted[0]
        def connect_selected(timeout_value):
            family,socktype,proto,_,sockaddr=selected
            raw=socket.socket(family,socktype,proto)
            try:
                raw.settimeout(timeout_value);raw.connect(sockaddr);return raw
            except Exception:
                raw.close();raise
        class PinnedHTTP(http.client.HTTPConnection):
            def connect(connection):
                connection.sock=connect_selected(connection.timeout)
        class PinnedHTTPS(http.client.HTTPSConnection):
            def connect(connection):
                raw=connect_selected(connection.timeout)
                connection.sock=connection._context.wrap_socket(
                  raw,server_hostname=parsed.hostname)
        cls=PinnedHTTPS if parsed.scheme=='https' else PinnedHTTP
        connection=cls(parsed.hostname,port=port,timeout=timeout,
          context=ssl.create_default_context()) if parsed.scheme=='https' else cls(
          parsed.hostname,port=port,timeout=timeout)
        # None means the adapter's default inference endpoint.  An explicit
        # empty suffix means the parsed URL itself (for example /pricing).
        # Do not collapse those two contracts with truthiness.
        suffix='/v1/chat/completions' if endpoint_path is None else endpoint_path
        path=parsed.path.rstrip('/')+suffix
        path=path or '/'
        if parsed.query:path+='?'+parsed.query
        request_headers=dict(headers);request_headers['Host']=parsed.netloc
        try:
            connection.request(method,path,body=body,headers=request_headers)
            return connection,connection.getresponse()
        except Exception:
            connection.close()
            raise

    def invoke(self, base_url, secret, model_id, messages, timeout,
               max_output_tokens=None):
        parsed=urlparse(base_url)
        url = base_url.rstrip('/') + '/v1/chat/completions'
        payload={'model': model_id, 'messages': messages,'stream': False}
        if max_output_tokens is not None:payload['max_tokens']=max_output_tokens
        body = canonical(payload).encode('utf-8')
        headers={'Authorization': 'Bearer ' + secret,
                 'Content-Type': 'application/json','Accept': 'application/json',
                 'User-Agent': 'Xuanjun-TEST-ONLY-Adapter'}
        request = urllib.request.Request(url,data=body,method='POST',headers=headers)
        connection=None
        try:
            if self.opener is None:
                connection,response=self._pinned_open(parsed,body,headers,timeout)
                if response.status in (401,402,429) or response.status>=300:
                    kind=('AUTH' if response.status==401 else
                          'BILLING' if response.status==402 else
                          'RATE_LIMIT' if response.status==429 else 'HTTP')
                    raise ProviderError(kind,'HTTP_%d'%response.status,response.status==429 or response.status>=500)
            else:response = self.opener(request, timeout=timeout)
            raw = response.read(2 * 1024 * 1024 + 1)
            if len(raw) > 2 * 1024 * 1024:
                raise ProviderError('RESPONSE_TOO_LARGE', 'body limit')
            value = json.loads(raw.decode('utf-8'))
        except urllib.error.HTTPError as exc:
            if exc.code == 401:
                raise ProviderError('AUTH', 'HTTP_401')
            if exc.code == 402:
                raise ProviderError('BILLING', 'HTTP_402')
            if exc.code == 429:
                raise ProviderError('RATE_LIMIT', 'HTTP_429', True)
            raise ProviderError('HTTP', 'HTTP_%d' % exc.code,
                                500 <= exc.code < 600)
        except (TimeoutError, socket_timeout()):
            raise ProviderError('TIMEOUT_UNKNOWN', 'timeout', False)
        except ProviderError:
            raise
        except Exception as exc:
            # A POST may already have reached the provider.  Connection reset,
            # wrapped timeouts and malformed replies are therefore UNKNOWN,
            # never safe automatic retries.
            raise ProviderError('TRANSPORT_UNKNOWN', type(exc).__name__, False)
        finally:
            if connection is not None:connection.close()
        try:
            content = value['choices'][0]['message']['content']
            usage = value.get('usage')
            if not isinstance(content, str):
                raise TypeError()
            if usage is not None and not isinstance(usage,dict):raise TypeError()
            usage=usage or {}
            def token(name):
                value=usage.get(name)
                if value is None:return None
                if type(value) is not int or value<0:raise TypeError()
                return value
            parsed_usage = {'input_tokens':token('prompt_tokens'),
              'output_tokens':token('completion_tokens'),
              'total_tokens':token('total_tokens')}
            if (parsed_usage['total_tokens'] is not None and
                    parsed_usage['input_tokens'] is not None and
                    parsed_usage['output_tokens'] is not None and
                    parsed_usage['total_tokens'] != parsed_usage['input_tokens']+
                    parsed_usage['output_tokens']):
                raise TypeError()
            def detail(container,name,base_name):
                # Per-task finance metering: real provider detail fields only.
                # Absent or overlapping-inconsistent values stay None (unknown),
                # never 0, and never block the original request flow.
                inner=usage.get(container)
                value=inner.get(name) if isinstance(inner,dict) else None
                if type(value) is not int or value<0:return None
                base=parsed_usage[base_name]
                if base is not None and value>base:return None
                return value
            parsed_usage['cached_tokens']=detail('prompt_tokens_details',
              'cached_tokens','input_tokens')
            parsed_usage['reasoning_tokens']=detail('completion_tokens_details',
              'reasoning_tokens','output_tokens')
        except Exception:
            raise ProviderError('PROTOCOL', 'INVALID_RESPONSE_SHAPE')
        return {'content': content, 'usage': parsed_usage,
                'provider_request_id': value.get('id', UNKNOWN)}

    def list_models(self, base_url, secret, timeout):
        """Authenticate with the provider and read its model catalogue.

        This GET performs no inference and never treats a successful catalogue
        response as proof that a model can be called or that usage is free.
        """
        parsed=urlparse(base_url);url=base_url.rstrip('/')+'/v1/models'
        headers={'Authorization':'Bearer '+secret,'Accept':'application/json',
          'User-Agent':'Xuanjun-TEST-ONLY-Connection-Test'}
        request=urllib.request.Request(url,method='GET',headers=headers)
        connection=None
        try:
            if self.opener is None:
                connection,response=self._pinned_open(parsed,None,headers,timeout,
                  method='GET',endpoint_path='/v1/models')
                status=response.status
                if status in (401,403,429) or status>=300:
                    kind=('AUTH' if status in (401,403) else
                          'RATE_LIMIT' if status==429 else 'HTTP')
                    raise ProviderError(kind,'HTTP_%d'%status,
                      status==429 or status>=500)
            else:response=self.opener(request,timeout=timeout)
            raw=response.read(2*1024*1024+1)
            if len(raw)>2*1024*1024:
                raise ProviderError('RESPONSE_TOO_LARGE','body limit')
            value=json.loads(raw.decode('utf-8'))
        except urllib.error.HTTPError as exc:
            if exc.code in (401,403):raise ProviderError('AUTH','HTTP_%d'%exc.code)
            if exc.code==429:raise ProviderError('RATE_LIMIT','HTTP_429',True)
            raise ProviderError('HTTP','HTTP_%d'%exc.code,500<=exc.code<600)
        except (TimeoutError,socket_timeout()):
            raise ProviderError('TIMEOUT','timeout',False)
        except ProviderError:raise
        except Exception as exc:
            raise ProviderError('TRANSPORT',type(exc).__name__,False)
        finally:
            if connection is not None:connection.close()
        try:
            rows=value['data']
            if not isinstance(rows,list):raise TypeError()
            models=[]
            for row in rows:
                model_id=row.get('id') if isinstance(row,dict) else None
                if isinstance(model_id,str) and model_id and len(model_id)<=256:
                    models.append(model_id)
            models=sorted(set(models))
            if not models:raise TypeError()
            if len(models)>500:models=models[:500]
        except Exception:
            raise ProviderError('PROTOCOL','INVALID_MODEL_LIST')
        return models


class SiliconFlowAdapter(OpenAICompatibleAdapter):
    adapter_type = 'siliconflow'


def socket_timeout():
    import socket
    return socket.timeout


def _host_lifecycle_transaction(method):
    """Opt-in host binding checked under the existing SQLite writer lock."""
    def guarded(self, *args, **kwargs):
        binding=kwargs.pop('_host_binding',None)
        acceptance_check=kwargs.pop('_host_acceptance_check',None)
        if acceptance_check is not None and (binding is None or method.__name__!='accept_candidate'):
            raise ValueError('HOST_ACCEPTANCE_CHECK_SCOPE_REQUIRED')
        if binding is None:return method(self,*args,**kwargs)
        if self.db.in_transaction:raise ValueError('CLEAN_HOST_TRANSACTION_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            self.assert_host_lifecycle(binding)
            evidence=acceptance_check() if acceptance_check is not None else None
            result=method(self,*args,**kwargs)
            if acceptance_check is not None:
                self._audit(binding['principal_id'],'CANDIDATE_EVIDENCE_BOUND',binding['candidate_id'],evidence,self.clock())
            self.db.commit()
            return result
        except Exception:
            self.db.rollback()
            raise
    return guarded


class ModelControl(object):
    def __init__(self, gateway, context, master_key, clock=None, gateway_runtime=None, finance_metadata_authority=None):
        self.gateway = gateway
        if finance_metadata_authority is not None:gateway.finance_metadata_authority=finance_metadata_authority
        self.db = gateway.db
        self.context = context
        self.tenant_id = gateway.tenants.verify(context)
        self.master_key = master_key
        self.fernet = Fernet(master_key)
        self.clock = clock or time.time
        self._schema()
        self.gateway_runtime=gateway_runtime if gateway_runtime is not None else getattr(gateway,'native_model_runtime',None)
        if self.gateway_runtime is not None:gateway.native_model_runtime=self.gateway_runtime
        gateway_schema(self.db)
        self.db.commit()

    def _schema(self):
        statements = (
            '''CREATE TABLE IF NOT EXISTS model_providers(
              tenant_id TEXT NOT NULL,provider_id TEXT NOT NULL,
              display_name TEXT NOT NULL,adapter_type TEXT NOT NULL,
              base_url TEXT NOT NULL,enabled INTEGER NOT NULL,
              price_state TEXT NOT NULL,rate_limit_per_min INTEGER NOT NULL,
              concurrency_limit INTEGER NOT NULL,timeout_seconds REAL NOT NULL,
              retry_limit INTEGER NOT NULL,secret_cipher BLOB,secret_mask TEXT,
              config_version INTEGER NOT NULL,circuit_state TEXT NOT NULL,
              failure_count INTEGER NOT NULL,next_probe_at REAL,
              created_at REAL NOT NULL,updated_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,provider_id))''',
            '''CREATE TABLE IF NOT EXISTS model_catalog(
              tenant_id TEXT NOT NULL,provider_id TEXT NOT NULL,
              model_id TEXT NOT NULL,capabilities_json TEXT NOT NULL,
              enabled INTEGER NOT NULL,price_state TEXT NOT NULL,
              input_unit_cost REAL,output_unit_cost REAL,
              currency TEXT,price_version TEXT,
              PRIMARY KEY(tenant_id,provider_id,model_id),
              FOREIGN KEY(tenant_id,provider_id) REFERENCES
              model_providers(tenant_id,provider_id))''',
            '''CREATE TABLE IF NOT EXISTS role_templates(
              tenant_id TEXT NOT NULL,role_id TEXT NOT NULL,version TEXT NOT NULL,
              phase TEXT NOT NULL,capabilities_json TEXT NOT NULL,
              writer_allowed INTEGER NOT NULL,enabled INTEGER NOT NULL,
              review_kind TEXT,
              PRIMARY KEY(tenant_id,role_id,version))''',
            '''CREATE TABLE IF NOT EXISTS role_skill_bindings(
              tenant_id TEXT NOT NULL,role_id TEXT NOT NULL,role_version TEXT NOT NULL,
              skill_id TEXT NOT NULL,skill_version TEXT NOT NULL,
              review_sha256 TEXT NOT NULL,status TEXT NOT NULL,
              PRIMARY KEY(tenant_id,role_id,role_version,skill_id))''',
            '''CREATE TABLE IF NOT EXISTS model_assignments(
              tenant_id TEXT NOT NULL,task_id TEXT NOT NULL,attempt_id TEXT NOT NULL,
              role_id TEXT NOT NULL,role_version TEXT NOT NULL,principal_id TEXT NOT NULL,
              provider_id TEXT NOT NULL,model_id TEXT NOT NULL,state TEXT NOT NULL,
              reason TEXT NOT NULL,created_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,task_id,attempt_id,role_id))''',
            '''CREATE TABLE IF NOT EXISTS model_requests(
              tenant_id TEXT NOT NULL,request_id TEXT NOT NULL,
              idempotency_key TEXT NOT NULL,task_id TEXT NOT NULL,
              attempt_id TEXT NOT NULL,role_id TEXT NOT NULL,
              provider_id TEXT NOT NULL,model_id TEXT NOT NULL,
              state TEXT NOT NULL,payload_json TEXT NOT NULL,
              payload_sha256 TEXT NOT NULL,attempts INTEGER NOT NULL,
              next_attempt_at REAL NOT NULL,result_json TEXT,
              error_kind TEXT,lease_owner TEXT,lease_until REAL,
              last_heartbeat REAL,checkpoint_json TEXT,
              cancel_requested INTEGER NOT NULL DEFAULT 0,
              created_at REAL NOT NULL,updated_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,request_id),
              UNIQUE(tenant_id,idempotency_key))''',
            '''CREATE TABLE IF NOT EXISTS model_usage_events(
              tenant_id TEXT NOT NULL,request_id TEXT NOT NULL,
              provider_id TEXT NOT NULL,model_id TEXT NOT NULL,
              input_tokens INTEGER NOT NULL,output_tokens INTEGER NOT NULL,
              cost_state TEXT NOT NULL,cost_value REAL,outcome TEXT NOT NULL,
              observed_at REAL NOT NULL,cached_tokens INTEGER,
              reasoning_tokens INTEGER,PRIMARY KEY(tenant_id,request_id))''',
            '''CREATE TABLE IF NOT EXISTS model_call_attempts(
              tenant_id TEXT NOT NULL,request_id TEXT NOT NULL,
              attempt_number INTEGER NOT NULL,provider_id TEXT NOT NULL,
              model_id TEXT NOT NULL,worker_id TEXT NOT NULL,
              started_at REAL NOT NULL,PRIMARY KEY(tenant_id,request_id,
              attempt_number))''',
            '''CREATE TABLE IF NOT EXISTS model_audit(
              audit_id TEXT PRIMARY KEY,tenant_id TEXT NOT NULL,
              principal_id TEXT NOT NULL,action TEXT NOT NULL,target_id TEXT NOT NULL,
              detail_json TEXT NOT NULL,observed_at REAL NOT NULL)''',
            '''CREATE TABLE IF NOT EXISTS model_benchmark_cases(
              tenant_id TEXT NOT NULL,suite_version TEXT NOT NULL,
              case_id TEXT NOT NULL,capability TEXT NOT NULL,
              messages_json TEXT NOT NULL,expected_contains TEXT NOT NULL,
              PRIMARY KEY(tenant_id,suite_version,case_id))''',
            '''CREATE TABLE IF NOT EXISTS model_evaluations(
              tenant_id TEXT NOT NULL,evaluation_id TEXT NOT NULL,
              provider_id TEXT NOT NULL,model_id TEXT NOT NULL,
              suite_version TEXT NOT NULL,quality_score REAL NOT NULL,
              duration_ms INTEGER NOT NULL,input_tokens INTEGER NOT NULL,
              output_tokens INTEGER NOT NULL,retries INTEGER NOT NULL,
              rework_count INTEGER NOT NULL,state TEXT NOT NULL,
              evidence_json TEXT NOT NULL,observed_at REAL NOT NULL,
              input_usage_state TEXT NOT NULL DEFAULT 'KNOWN',
              output_usage_state TEXT NOT NULL DEFAULT 'KNOWN',
              PRIMARY KEY(tenant_id,evaluation_id))''',
            '''CREATE TABLE IF NOT EXISTS delivery_candidates(
              tenant_id TEXT NOT NULL,candidate_id TEXT NOT NULL,
              task_id TEXT NOT NULL,attempt_id TEXT NOT NULL,
              artifact_sha256 TEXT NOT NULL,checklist_sha256 TEXT NOT NULL,
              submitted_by TEXT NOT NULL,reviewed_by TEXT,accepted_by TEXT,
              state TEXT NOT NULL,findings_json TEXT NOT NULL,
              created_at REAL NOT NULL,updated_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,candidate_id))''',
            '''CREATE TABLE IF NOT EXISTS candidate_reviews(
              tenant_id TEXT NOT NULL,candidate_id TEXT NOT NULL,
              review_id TEXT NOT NULL,reviewer TEXT NOT NULL,
              review_kind TEXT,decision TEXT NOT NULL,findings_json TEXT NOT NULL,
              observed_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,candidate_id,review_id))''',
            '''CREATE TABLE IF NOT EXISTS module_settings(
              tenant_id TEXT NOT NULL,module_id TEXT NOT NULL,
              enabled INTEGER NOT NULL,version TEXT NOT NULL,
              updated_at REAL NOT NULL,PRIMARY KEY(tenant_id,module_id))''',
            '''CREATE TABLE IF NOT EXISTS task_work_specs(
              tenant_id TEXT NOT NULL,task_id TEXT NOT NULL,goal TEXT NOT NULL,
              deliverables_json TEXT NOT NULL,acceptance_json TEXT NOT NULL,
              created_at REAL NOT NULL,PRIMARY KEY(tenant_id,task_id))''',
            '''CREATE TABLE IF NOT EXISTS model_runtime_limits(
              tenant_id TEXT NOT NULL,provider_id TEXT NOT NULL,
              tpm_limit INTEGER NOT NULL,max_output_tokens INTEGER NOT NULL,
              tenant_budget REAL,task_budget REAL,
              updated_at REAL NOT NULL,PRIMARY KEY(tenant_id,provider_id))''',
            '''CREATE TABLE IF NOT EXISTS model_quota_status(
              tenant_id TEXT NOT NULL,provider_id TEXT NOT NULL,
              quota_state TEXT NOT NULL,quota_source TEXT NOT NULL,
              verified_at REAL,unavailable_reason TEXT,updated_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,provider_id),
              FOREIGN KEY(tenant_id,provider_id) REFERENCES
              model_providers(tenant_id,provider_id))''',
            '''CREATE TABLE IF NOT EXISTS model_request_bindings(
              tenant_id TEXT NOT NULL,request_id TEXT NOT NULL,
              provider_config_version INTEGER NOT NULL,
              connection_id TEXT,connection_config_version INTEGER,
              credential_generation INTEGER,credential_fingerprint TEXT,
              expected_input_tokens INTEGER NOT NULL,
              max_output_tokens INTEGER NOT NULL,allow_paid INTEGER NOT NULL,
              writer_principal TEXT,writer_fence INTEGER,writer_epoch INTEGER,
              writer_valid_until REAL,skill_snapshot_sha256 TEXT,
              work_spec_sha256 TEXT,module_version TEXT,
              PRIMARY KEY(tenant_id,request_id))''',
            '''CREATE TABLE IF NOT EXISTS model_request_reconciliations(
              tenant_id TEXT NOT NULL,request_id TEXT NOT NULL,
              attempt_number INTEGER NOT NULL,outcome TEXT NOT NULL,
              evidence_ref TEXT NOT NULL,result_sha256 TEXT,
              observed_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,request_id,attempt_number),
              FOREIGN KEY(tenant_id,request_id) REFERENCES
              model_requests(tenant_id,request_id))''',
            '''CREATE TABLE IF NOT EXISTS model_call_reservations(
              tenant_id TEXT NOT NULL,reservation_id TEXT NOT NULL,
              request_id TEXT NOT NULL,attempt_number INTEGER NOT NULL,
              task_id TEXT NOT NULL,provider_id TEXT NOT NULL,model_id TEXT NOT NULL,
              input_tokens INTEGER NOT NULL,output_tokens INTEGER NOT NULL,
              reserved_cost REAL,cost_state TEXT NOT NULL,state TEXT NOT NULL,
              created_at REAL NOT NULL,settled_at REAL,
              PRIMARY KEY(tenant_id,reservation_id))''',
            '''CREATE TABLE IF NOT EXISTS model_usage_attempts(
              tenant_id TEXT NOT NULL,request_id TEXT NOT NULL,
              attempt_number INTEGER NOT NULL,provider_id TEXT NOT NULL,
              model_id TEXT NOT NULL,input_tokens INTEGER,
              output_tokens INTEGER,cost_state TEXT NOT NULL,cost_value REAL,
              outcome TEXT NOT NULL,observed_at REAL NOT NULL,
              task_id TEXT,attempt_id TEXT,cached_tokens INTEGER,
              reasoning_tokens INTEGER,cost_basis TEXT,currency TEXT,
              price_version TEXT,billing_route TEXT,
              PRIMARY KEY(tenant_id,request_id,attempt_number))''',
            '''CREATE TABLE IF NOT EXISTS approved_skills(
              tenant_id TEXT NOT NULL,skill_id TEXT NOT NULL,
              skill_version TEXT NOT NULL,content_json TEXT NOT NULL,
              content_sha256 TEXT NOT NULL,review_sha256 TEXT NOT NULL,
              state TEXT NOT NULL,updated_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,skill_id,skill_version))''',
            '''CREATE TABLE IF NOT EXISTS role_instances(
              tenant_id TEXT NOT NULL,instance_id TEXT NOT NULL,
              role_id TEXT NOT NULL,role_version TEXT NOT NULL,
              state TEXT NOT NULL,desired_state TEXT NOT NULL,
              current_request_id TEXT,last_checkpoint_json TEXT,
              updated_at REAL NOT NULL,PRIMARY KEY(tenant_id,instance_id))''',
            '''CREATE TABLE IF NOT EXISTS acceptance_checklists(
              tenant_id TEXT NOT NULL,checklist_id TEXT NOT NULL,
              task_id TEXT NOT NULL,attempt_id TEXT NOT NULL,
              content_json TEXT NOT NULL,content_sha256 TEXT NOT NULL,
              all_required_passed INTEGER NOT NULL,has_unexecuted INTEGER NOT NULL,
              created_by TEXT NOT NULL,created_at REAL NOT NULL,
              PRIMARY KEY(tenant_id,checklist_id))''',
            '''CREATE TABLE IF NOT EXISTS candidate_snapshots(
              tenant_id TEXT NOT NULL,candidate_id TEXT NOT NULL,
              snapshot_json TEXT NOT NULL,snapshot_sha256 TEXT NOT NULL,
              created_at REAL NOT NULL,PRIMARY KEY(tenant_id,candidate_id))''',
        )
        self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            for statement in statements:
                self.db.execute(statement)
            review_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(candidate_reviews)')}
            if 'review_kind' not in review_columns:
                self.db.execute('ALTER TABLE candidate_reviews ADD COLUMN review_kind TEXT')
            role_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(role_templates)')}
            if 'review_kind' not in role_columns:
                self.db.execute('ALTER TABLE role_templates ADD COLUMN review_kind TEXT')
            binding_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(model_request_bindings)')}
            if 'writer_principal' not in binding_columns:
                self.db.execute('ALTER TABLE model_request_bindings ADD COLUMN writer_principal TEXT')
            if 'credential_fingerprint' not in binding_columns:
                self.db.execute('''ALTER TABLE model_request_bindings ADD COLUMN
                  credential_fingerprint TEXT''')
            if 'credential_generation' not in binding_columns:
                self.db.execute('''ALTER TABLE model_request_bindings ADD COLUMN
                  credential_generation INTEGER''')
            for name in ('source_metadata_json','source_metadata_mac'):
                if name not in binding_columns:
                    self.db.execute('ALTER TABLE model_request_bindings ADD COLUMN %s TEXT'%name)
            evaluation_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(model_evaluations)')}
            for name in ('input_usage_state','output_usage_state'):
                if name not in evaluation_columns:
                    self.db.execute("ALTER TABLE model_evaluations ADD COLUMN %s TEXT NOT NULL DEFAULT 'KNOWN'"%name)
            attempt_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(model_usage_attempts)')}
            for name,decl in (('task_id','TEXT'),('attempt_id','TEXT'),
                    ('cached_tokens','INTEGER'),('reasoning_tokens','INTEGER'),
                    ('cost_basis','TEXT'),('currency','TEXT'),
                    ('price_version','TEXT'),('billing_route','TEXT')):
                if name not in attempt_columns:
                    self.db.execute('ALTER TABLE model_usage_attempts ADD COLUMN %s %s'%(name,decl))
            event_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(model_usage_events)')}
            for name in ('cached_tokens','reasoning_tokens'):
                if name not in event_columns:
                    self.db.execute('ALTER TABLE model_usage_events ADD COLUMN %s INTEGER'%name)
            catalog_columns={x['name'] for x in self.db.execute(
              'PRAGMA table_info(model_catalog)')}
            for name in ('currency','price_version'):
                if name not in catalog_columns:
                    self.db.execute('ALTER TABLE model_catalog ADD COLUMN %s TEXT'%name)

    @staticmethod
    def _origin(value):
        parsed=urlsplit(value)
        port=parsed.port or (443 if parsed.scheme=='https' else 80)
        return '%s://%s:%d'%(parsed.scheme.lower(),parsed.hostname.lower(),port)

    def _principal(self):
        self.gateway.tenants.verify(self.context)
        return self.context['principal_id']

    def _admin(self):
        principal = self._principal()
        if not principal.startswith('admin:'):
            raise ValueError('MODEL_ADMIN_REQUIRED')
        return principal

    def _audit(self, principal, action, target, detail, now):
        forbidden=('secret','api_key','token','secret_cipher','authorization')
        def redact(value):
            if isinstance(value,dict):
                return {key:redact(item) for key,item in value.items()
                        if not any(mark in key.lower() for mark in forbidden)}
            if isinstance(value,list):return [redact(item) for item in value]
            return value
        safe = redact(dict(detail))
        seed = canonical({'tenant': self.tenant_id, 'principal': principal,
                          'action': action, 'target': target, 'at': now,
                          'detail': safe})
        audit_id = hashlib.sha256(seed.encode('utf-8')).hexdigest()
        self.db.execute('INSERT INTO model_audit VALUES (?,?,?,?,?,?,?)',
            (audit_id, self.tenant_id, principal, action, target,
             canonical(safe), now))

    def upsert_provider(self, value, secret=None, now=None):
        principal = self._admin(); now = self.clock() if now is None else now
        required = {'provider_id','display_name','adapter_type','base_url',
                    'enabled','price_state','rate_limit_per_min',
                    'concurrency_limit','timeout_seconds','retry_limit'}
        if not isinstance(value, dict) or set(value) != required:
            raise ValueError('EXACT_PROVIDER_CONFIG_REQUIRED')
        for key in ('provider_id','display_name','adapter_type','base_url'):
            _text(value[key], key)
        if value['adapter_type'] not in ADAPTERS:
            raise ValueError('SUPPORTED_ADAPTER_REQUIRED')
        if value['price_state'] not in PRICE_STATES:
            raise ValueError('VALID_PRICE_STATE_REQUIRED')
        if type(value['enabled']) is not bool:
            raise ValueError('BOOLEAN_ENABLED_REQUIRED')
        for name in ('rate_limit_per_min','concurrency_limit','retry_limit'):
            if type(value[name]) is not int or value[name] < (0 if name=='retry_limit' else 1):
                raise ValueError('VALID_%s_REQUIRED' % name.upper())
        _number(value['timeout_seconds'], 'timeout_seconds', 0.05)
        parsed=urlparse(value['base_url'])
        hostname=(parsed.hostname or '').lower()
        loopback_http=(parsed.scheme=='http' and hostname in
                       ('127.0.0.1','localhost'))
        safe_https=(parsed.scheme=='https' and hostname not in
                    ('localhost','127.0.0.1','::1') and '.' in hostname and
                    not hostname.endswith(('.local','.internal')))
        try:
            address=ipaddress.ip_address(hostname)
            if address.is_private or address.is_loopback or address.is_link_local:
                safe_https=False
        except ValueError:
            pass
        if parsed.username or parsed.password or parsed.query or parsed.fragment:
            raise ValueError('SAFE_PROVIDER_URL_REQUIRED')
        if not (loopback_http or safe_https):
            raise ValueError('SAFE_PROVIDER_URL_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            existing = self.db.execute('''SELECT * FROM model_providers
              WHERE tenant_id=? AND provider_id=?''',
              (self.tenant_id,value['provider_id'])).fetchone()
            if value['price_state']=='KNOWN_PAID':
                incompatible=self.db.execute('''SELECT 1 FROM model_catalog WHERE
                  tenant_id=? AND provider_id=? AND (price_state!='KNOWN_PAID' OR
                  input_unit_cost IS NULL OR output_unit_cost IS NULL) LIMIT 1''',(
                  self.tenant_id,value['provider_id'])).fetchone()
                if incompatible is not None:
                    raise ValueError('PAID_PROVIDER_MODELS_REQUIRE_EXPLICIT_COSTS')
            if existing is None and self.db.execute('''SELECT COUNT(*) FROM
              model_providers WHERE tenant_id=?''',(self.tenant_id,)).fetchone()[0] >= 10:
                raise ValueError('PROVIDER_LIMIT_10')
            cipher = existing['secret_cipher'] if existing else None
            mask = existing['secret_mask'] if existing else None
            destination_changed=(existing is not None and
              self._origin(existing['base_url'])!=self._origin(value['base_url']))
            if destination_changed and secret is None:
                # Credentials are destination-bound.  Moving a provider must
                # never silently carry the old bearer secret to a new origin.
                cipher=None;mask=None
            if secret is not None:
                if not isinstance(secret,str) or len(secret)<8 or '\n' in secret or '\r' in secret:
                    raise ValueError('VALID_PROVIDER_SECRET_REQUIRED')
                cipher = self.fernet.encrypt(secret.encode('utf-8'))
                mask = '••••' + secret[-4:]
            version = (existing['config_version'] + 1) if existing else 1
            created = existing['created_at'] if existing else now
            self.db.execute('''INSERT OR REPLACE INTO model_providers VALUES
              (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
              (self.tenant_id,value['provider_id'],value['display_name'],
               value['adapter_type'],value['base_url'],int(value['enabled']),
               value['price_state'],value['rate_limit_per_min'],
               value['concurrency_limit'],value['timeout_seconds'],
               value['retry_limit'],cipher,mask,version,'CLOSED',0,None,
               created,now))
            # Local fixtures are the only configuration whose zero-cost quota
            # is mechanically known in this package.  Every external provider
            # starts (and returns after material reconfiguration) at UNKNOWN;
            # an administrator must record a fresh, attributable verification
            # before any request can be reserved.
            if loopback_http:
                quota=('AVAILABLE','TEST_ONLY_LOCAL_FIXTURE',now,None)
            else:
                quota=(UNKNOWN,'UNKNOWN',None,'QUOTA_OR_COST_NOT_VERIFIED')
            self.db.execute('''INSERT OR REPLACE INTO model_quota_status VALUES
              (?,?,?,?,?,?,?)''',(self.tenant_id,value['provider_id'],quota[0],
              quota[1],quota[2],quota[3],now))
            self._audit(principal,'PROVIDER_UPSERT',value['provider_id'],
                        {'config_version':version,'secret_replaced':secret is not None,
                         'destination_changed':destination_changed,
                         'reauthorization_required':destination_changed and secret is None},now)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return {'provider_id':value['provider_id'],'config_version':version,
                'secret_mask':mask,'secret_configured':cipher is not None}

    def set_quota_status(self,provider_id,quota_state,quota_source,
                         verified_at=None,unavailable_reason=None,now=None):
        principal=self._admin();now=self.clock() if now is None else now
        if quota_state not in QUOTA_STATES:
            raise ValueError('VALID_QUOTA_STATE_REQUIRED')
        _text(quota_source,'quota_source')
        if quota_state=='AVAILABLE':
            _number(verified_at,'verified_at')
            if quota_source=='UNKNOWN' or verified_at>now+5:
                raise ValueError('ATTRIBUTABLE_CURRENT_QUOTA_VERIFICATION_REQUIRED')
            if unavailable_reason is not None:
                raise ValueError('AVAILABLE_QUOTA_HAS_NO_UNAVAILABLE_REASON')
        else:
            if verified_at is not None:_number(verified_at,'verified_at')
            _text(unavailable_reason,'unavailable_reason')
        if self.db.execute('''SELECT 1 FROM model_providers WHERE tenant_id=?
          AND provider_id=?''',(self.tenant_id,provider_id)).fetchone() is None:
            raise ValueError('PROVIDER_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            self.db.execute('''INSERT OR REPLACE INTO model_quota_status VALUES
              (?,?,?,?,?,?,?)''',(self.tenant_id,provider_id,quota_state,
              quota_source,verified_at,unavailable_reason,now))
            self._audit(principal,'PROVIDER_QUOTA_STATUS_SET',provider_id,
              {'quota_state':quota_state,'quota_source':quota_source,
               'verified_at':verified_at,'unavailable_reason':unavailable_reason},now)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return {'provider_id':provider_id,'quota_state':quota_state,
                'quota_source':quota_source,'verified_at':verified_at,
                'unavailable_reason':unavailable_reason}

    def record_free_model_preflight(self,provider_id,model_id,source_uri,
                                    source_sha256,price_observed_at,
                                    visibility_observed_at,now=None):
        """Record attributable zero-price evidence without claiming quota.

        Model visibility and a public zero price do not prove remaining quota
        or current callability.  This method deliberately leaves the dynamic
        quota/callability gate UNKNOWN until one controlled real benchmark
        succeeds.
        """
        principal=self._admin();now=self.clock() if now is None else now
        if source_uri!='https://siliconflow.cn/pricing':
            raise ValueError('OFFICIAL_PRICING_SOURCE_REQUIRED')
        _sha(source_sha256,'source_sha256')
        _number(price_observed_at,'price_observed_at')
        _number(visibility_observed_at,'visibility_observed_at')
        if (price_observed_at>now+5 or now-price_observed_at>300 or
                visibility_observed_at>now+5 or
                now-visibility_observed_at>300):
            raise ValueError('CURRENT_PRICE_EVIDENCE_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            provider=self.db.execute('''SELECT * FROM model_providers WHERE
              tenant_id=? AND provider_id=? AND enabled=1''',(self.tenant_id,
              provider_id)).fetchone()
            model=self.db.execute('''SELECT * FROM model_catalog WHERE tenant_id=?
              AND provider_id=? AND model_id=? AND enabled=1''',(self.tenant_id,
              provider_id,model_id)).fetchone()
            if provider is None or model is None:
                raise ValueError('ACTIVE_MODEL_REQUIRED')
            parsed=urlparse(provider['base_url'])
            if (provider['adapter_type']!='siliconflow' or
                    (parsed.hostname or '').lower()!='api.siliconflow.cn' or
                    model_id!='Qwen/Qwen2.5-7B-Instruct'):
                raise ValueError('EXACT_SILICONFLOW_FREE_MODEL_REQUIRED')
            self.db.execute('''UPDATE model_providers SET price_state='KNOWN_FREE',
              updated_at=? WHERE tenant_id=? AND provider_id=?''',(now,
              self.tenant_id,provider_id))
            self.db.execute('''UPDATE model_catalog SET price_state='KNOWN_FREE',
              input_unit_cost=0,output_unit_cost=0 WHERE tenant_id=? AND
              provider_id=? AND model_id=?''',(self.tenant_id,provider_id,
              model_id))
            self.db.execute('''INSERT OR REPLACE INTO model_quota_status VALUES
              (?,?,?,?,?,?,?)''',(self.tenant_id,provider_id,UNKNOWN,
              'PRICE_ZERO_AND_MODEL_VISIBLE_CALLABILITY_UNPROVEN',None,
              'REAL_BENCHMARK_REQUIRED_NO_BALANCE_ASSERTION',now))
            self._audit(principal,'ZERO_PRICE_EVIDENCE_VERIFIED',model_id,
              {'provider_id':provider_id,'model_id':model_id,
               'source_uri':source_uri,'source_sha256':source_sha256,
               'price_source_observed_at':price_observed_at,
               'model_visibility_source':'AUTHENTICATED_GET_/v1/models',
               'model_visibility_observed_at':visibility_observed_at,
               'model_visibility_result':'EXACT_MODEL_VISIBLE_NOT_QUOTA',
               'input_unit_cost':0,'output_unit_cost':0,
               'quota_balance':'NOT_ASSERTED'},now)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return {'provider_id':provider_id,'model_id':model_id,
                'price_state':'KNOWN_FREE','input_unit_cost':0,
                'output_unit_cost':0,'source_uri':source_uri,
                'source_sha256':source_sha256,
                'price_source_observed_at':price_observed_at,
                'model_visibility_source':'AUTHENTICATED_GET_/v1/models',
                'model_visibility_observed_at':visibility_observed_at,
                'quota_state':UNKNOWN,
                'quota_source':'PRICE_ZERO_AND_MODEL_VISIBLE_CALLABILITY_UNPROVEN'}

    def set_runtime_limits(self,provider_id,tpm_limit,max_output_tokens,
                           tenant_budget=None,task_budget=None,now=None):
        self._admin();now=self.clock() if now is None else now
        for name,value in (('tpm_limit',tpm_limit),
                           ('max_output_tokens',max_output_tokens)):
            if type(value) is not int or value<1:
                raise ValueError('VALID_%s_REQUIRED'%name.upper())
        for name,value in (('tenant_budget',tenant_budget),
                           ('task_budget',task_budget)):
            if value is not None:_number(value,name)
        if self.db.execute('''SELECT 1 FROM model_providers WHERE tenant_id=?
          AND provider_id=?''',(self.tenant_id,provider_id)).fetchone() is None:
            raise ValueError('PROVIDER_REQUIRED')
        self.db.execute('''INSERT OR REPLACE INTO model_runtime_limits VALUES
          (?,?,?,?,?,?,?)''',(self.tenant_id,provider_id,tpm_limit,
          max_output_tokens,tenant_budget,task_budget,now));self.db.commit()
        return {'provider_id':provider_id,'tpm_limit':tpm_limit,
                'max_output_tokens':max_output_tokens}

    def register_skill(self,skill_id,skill_version,content,review_sha256,
                       now=None):
        self._admin();now=self.clock() if now is None else now
        _sha(review_sha256,'review_sha256')
        if not isinstance(content,dict) or not content:
            raise ValueError('SKILL_CONTENT_REQUIRED')
        body=canonical(content);digest=hashlib.sha256(body.encode()).hexdigest()
        self.db.execute('''INSERT INTO approved_skills VALUES
          (?,?,?,?,?,?,?,?)''',(self.tenant_id,_text(skill_id,'skill_id'),
          _text(skill_version,'skill_version'),body,digest,review_sha256,
          'APPROVED',now));self.db.commit()
        return {'skill_id':skill_id,'skill_version':skill_version,
                'content_sha256':digest,'state':'APPROVED'}

    def revoke_skill(self,skill_id,skill_version,now=None):
        self._admin();now=self.clock() if now is None else now
        changed=self.db.execute('''UPDATE approved_skills SET state='REVOKED',
          updated_at=? WHERE tenant_id=? AND skill_id=? AND skill_version=?''',
          (now,self.tenant_id,skill_id,skill_version)).rowcount;self.db.commit()
        if changed!=1:raise KeyError(skill_id)
        return {'skill_id':skill_id,'state':'REVOKED'}

    def register_checklist(self,task_id,items,created_by,now=None):
        now=self.clock() if now is None else now
        self.gateway.assert_task_context(self.context,task_id)
        if created_by!=self._principal():raise ValueError('AUTHENTICATED_ACTOR_REQUIRED')
        if not isinstance(items,list) or not items:raise ValueError('CHECKLIST_ITEMS_REQUIRED')
        spec=self.db.execute('''SELECT acceptance_json FROM task_work_specs WHERE
          tenant_id=? AND task_id=?''',(self.tenant_id,task_id)).fetchone()
        if spec is None:raise ValueError('TASK_WORK_SPEC_REQUIRED')
        required_ids=json.loads(spec['acceptance_json'])
        if (not isinstance(required_ids,list) or not required_ids or
                any(not isinstance(x,str) or not x for x in required_ids) or
                len(required_ids)!=len(set(required_ids))):
            raise ValueError('SERVER_ACCEPTANCE_SET_REQUIRED')
        normalized=[]
        for item in items:
            if (not isinstance(item,dict) or set(item)!=
                    {'id','required','result','evidence'}):
                raise ValueError('EXACT_CHECKLIST_ITEM_REQUIRED')
            if item['result'] not in ('PASS','FAIL','NOT_EXECUTED'):
                raise ValueError('CHECKLIST_RESULT_REQUIRED')
            if (item['required'] is not True or item['result']!='PASS' or
                    not isinstance(item['evidence'],str) or
                    item['evidence'] in ('',UNKNOWN)):
                raise ValueError('REQUIRED_CHECK_EVIDENCE_REQUIRED')
            normalized.append(item)
        if sorted(x['id'] for x in normalized)!=sorted(required_ids):
            raise ValueError('ACCEPTANCE_COVERAGE_MISMATCH')
        body=canonical(normalized);digest=hashlib.sha256(body.encode()).hexdigest()
        task=self.gateway.supervisor._task(task_id)
        checklist_id=hashlib.sha256(canonical({'tenant':self.tenant_id,
          'task':task_id,'attempt':task['attempt_id'],'content':digest}).encode()).hexdigest()
        all_pass=all((not x['required']) or x['result']=='PASS' for x in normalized)
        has_unexecuted=any(x['result']=='NOT_EXECUTED' for x in normalized)
        self.db.execute('''INSERT OR IGNORE INTO acceptance_checklists VALUES
          (?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,checklist_id,task_id,
          task['attempt_id'],body,digest,int(all_pass),int(has_unexecuted),
          created_by,now));self.db.commit()
        return {'checklist_id':checklist_id,'content_sha256':digest,
                'all_required_passed':all_pass,'has_unexecuted':has_unexecuted}

    def configure_instance(self,instance_id,role_id,role_version,desired_state,
                           now=None):
        self._admin();now=self.clock() if now is None else now
        if desired_state not in ('RUNNING','STOPPED'):
            raise ValueError('INSTANCE_DESIRED_STATE_REQUIRED')
        role=self.db.execute('''SELECT 1 FROM role_templates WHERE tenant_id=? AND
          role_id=? AND version=? AND enabled=1''',(self.tenant_id,role_id,
          role_version)).fetchone()
        if role is None:raise ValueError('ACTIVE_ROLE_REQUIRED')
        existing=self.db.execute('''SELECT * FROM role_instances WHERE tenant_id=?
          AND instance_id=?''',(self.tenant_id,instance_id)).fetchone()
        current_request=existing['current_request_id'] if existing else None
        state=('DRAINING' if desired_state=='STOPPED' and current_request else
               'STOPPED' if desired_state=='STOPPED' else
               existing['state'] if existing and existing['state']=='RUNNING' else 'IDLE')
        self.db.execute('''INSERT OR REPLACE INTO role_instances VALUES
          (?,?,?,?,?,?,?,?,?)''',(self.tenant_id,_text(instance_id,'instance_id'),
          role_id,role_version,state,desired_state,current_request,
          existing['last_checkpoint_json'] if existing else canonical(
          {'state':'CONFIGURED'}),now));self.db.commit()
        return {'instance_id':instance_id,'state':state,
                'desired_state':desired_state}

    def disable_provider(self, provider_id, now=None):
        principal=self._admin();now=self.clock() if now is None else now
        self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            changed=self.db.execute('''UPDATE model_providers SET enabled=0,
              updated_at=? WHERE tenant_id=? AND provider_id=?''',
              (now,self.tenant_id,_text(provider_id,'provider_id'))).rowcount
            if changed!=1: raise KeyError(provider_id)
            self.db.execute('''UPDATE model_requests SET state='CANCELLED',
              error_kind='PROVIDER_DISABLED',updated_at=? WHERE tenant_id=?
              AND provider_id=? AND state IN ('QUEUED','RETRY_WAIT')''',
              (now,self.tenant_id,provider_id))
            self._audit(principal,'PROVIDER_DISABLED',provider_id,{},now)
        return {'provider_id':provider_id,'enabled':False}

    def list_providers(self):
        self._principal()
        result=[]
        for row in self.db.execute('''SELECT provider_id,display_name,
          adapter_type,base_url,enabled,price_state,rate_limit_per_min,
          concurrency_limit,timeout_seconds,retry_limit,secret_mask,
          config_version,circuit_state,failure_count,updated_at FROM
          model_providers WHERE tenant_id=? ORDER BY provider_id''',(self.tenant_id,)):
            item=dict(row);item['enabled']=bool(item['enabled'])
            item['secret_configured']=item['secret_mask'] is not None
            result.append(item)
        return result

    def provider_secret(self, provider_id):
        row=self.db.execute('''SELECT secret_cipher FROM model_providers
          WHERE tenant_id=? AND provider_id=? AND enabled=1''',
          (self.tenant_id,provider_id)).fetchone()
        if row is None or row['secret_cipher'] is None:
            raise ValueError('ACTIVE_PROVIDER_SECRET_REQUIRED')
        try:return self.fernet.decrypt(row['secret_cipher']).decode('utf-8')
        except InvalidToken:raise ValueError('PROVIDER_SECRET_DECRYPT_FAILED')

    def _credential_fingerprint(self,provider_id,connection_id,secret):
        identity=canonical({'tenant_id':self.tenant_id,
          'provider_id':provider_id,'connection_id':connection_id})
        return hmac.new(self.master_key,(identity+'\0'+secret).encode('utf-8'),
                        hashlib.sha256).hexdigest()

    def _binding_credential(self,provider_id,connection_id,base_url,now):
        if connection_id:
            row=self.db.execute('''SELECT * FROM service_connections WHERE
              tenant_id=? AND connection_id=?''',(self.tenant_id,
              connection_id)).fetchone()
            if (row is None or row['provider_id']!=provider_id or
                    row['status']!='ACTIVE' or row['secret_cipher'] is None or
                    row['purpose']!='MODEL_INFERENCE' or
                    row['destination_origin']!=self._origin(base_url) or
                    (row['auth_type']=='OAUTH2_AUTH_CODE_PKCE' and
                     (row['access_expires_at'] is None or
                      now>=row['access_expires_at']))):
                raise ValueError('ACTIVE_PROVIDER_CONNECTION_REQUIRED')
            try:secret=self.fernet.decrypt(row['secret_cipher']).decode('utf-8')
            except InvalidToken:
                raise ValueError('CONNECTION_CREDENTIAL_DECRYPT_FAILED')
            version=row['config_version']
            generation=row['credential_generation']
        else:
            secret=self.provider_secret(provider_id);version=None
            generation=self.db.execute('''SELECT config_version FROM
              model_providers WHERE tenant_id=? AND provider_id=?''',(
              self.tenant_id,provider_id)).fetchone()['config_version']
        return secret,version,generation,self._credential_fingerprint(
          provider_id,connection_id,secret)

    def upsert_model(self, value):
        self._admin()
        required={'provider_id','model_id','capabilities','enabled','price_state',
                  'input_unit_cost','output_unit_cost'}
        if not isinstance(value,dict) or not required.issubset(set(value)) or \
                set(value)-required-{'currency','price_version'}:
            raise ValueError('EXACT_MODEL_CONFIG_REQUIRED')
        for key in ('currency','price_version'):
            if value.get(key) is not None:_text(value[key],key)
        if not isinstance(value['capabilities'],list) or not value['capabilities']:
            raise ValueError('MODEL_CAPABILITIES_REQUIRED')
        if value['price_state'] not in PRICE_STATES:raise ValueError('VALID_PRICE_STATE_REQUIRED')
        for key in ('input_unit_cost','output_unit_cost'):
            if value[key] is not None:_number(value[key],key)
        if value['price_state']==UNKNOWN and (value['input_unit_cost'] is not None or value['output_unit_cost'] is not None):
            raise ValueError('UNKNOWN_PRICE_MUST_NOT_HAVE_COST')
        if value['price_state']=='KNOWN_PAID' and (
                value['input_unit_cost'] is None or
                value['output_unit_cost'] is None):
            raise ValueError('KNOWN_PAID_UNIT_COSTS_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            provider=self.db.execute('''SELECT price_state FROM model_providers
              WHERE tenant_id=? AND provider_id=?''',(self.tenant_id,
              value['provider_id'])).fetchone()
            if provider is None:raise ValueError('PROVIDER_REQUIRED')
            if (provider['price_state']=='KNOWN_PAID' and
                    value['price_state']!='KNOWN_PAID'):
                raise ValueError('PAID_PROVIDER_MODEL_MUST_BE_KNOWN_PAID')
            self.db.execute('''INSERT OR REPLACE INTO model_catalog(tenant_id,
              provider_id,model_id,capabilities_json,enabled,price_state,
              input_unit_cost,output_unit_cost,currency,price_version) VALUES
              (?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,
              _text(value['provider_id'],'provider_id'),
              _text(value['model_id'],'model_id'),
              canonical(sorted(set(value['capabilities']))),int(value['enabled']),
              value['price_state'],value['input_unit_cost'],value['output_unit_cost'],
              value.get('currency'),value.get('price_version')))
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return {'provider_id':value['provider_id'],'model_id':value['model_id']}

    def create_role(self, value):
        self._admin();required={'role_id','version','phase','capabilities',
          'writer_allowed','enabled','review_kind'}
        if not isinstance(value,dict) or set(value)!=required:raise ValueError('EXACT_ROLE_TEMPLATE_REQUIRED')
        if value['phase'] not in PHASES:raise ValueError('VALID_ROLE_PHASE_REQUIRED')
        if value['phase']!='EXECUTOR' and value['writer_allowed'] is not False:
            raise ValueError('REVIEW_ACCEPT_NO_WRITER')
        if value['phase']=='REVIEWER':
            if value['review_kind'] not in ('QA','SECURITY'):
                raise ValueError('REVIEWER_MANDATE_REQUIRED')
        elif value['review_kind'] is not None:
            raise ValueError('NON_REVIEWER_MANDATE_FORBIDDEN')
        self.db.execute('INSERT INTO role_templates VALUES (?,?,?,?,?,?,?,?)',
          (self.tenant_id,_text(value['role_id'],'role_id'),_text(value['version'],'version'),
           value['phase'],canonical(sorted(set(value['capabilities']))),
           int(value['writer_allowed']),int(value['enabled']),value['review_kind']))
        self.db.commit();return {'role_id':value['role_id'],'version':value['version']}

    def bind_skill(self, role_id, role_version, skill_id, skill_version,
                   review_sha256, status):
        self._admin()
        if status!='APPROVED':
            raise ValueError('APPROVED_SKILL_REVIEW_REQUIRED')
        _sha(review_sha256,'review_sha256')
        skill=self.db.execute('''SELECT * FROM approved_skills WHERE tenant_id=?
          AND skill_id=? AND skill_version=? AND state='APPROVED' ''',(
          self.tenant_id,skill_id,skill_version)).fetchone()
        if skill is None or skill['review_sha256']!=review_sha256:
            raise ValueError('APPROVED_SKILL_CONTENT_REQUIRED')
        self.db.execute('INSERT INTO role_skill_bindings VALUES (?,?,?,?,?,?,?)',
          (self.tenant_id,role_id,role_version,skill_id,skill_version,
           review_sha256,status));self.db.commit()
        return {'skill_id':skill_id,'status':status}

    def assign(self, task_id, role_id, role_version, principal_id,
               allow_paid=False, now=None, provider_id=None, model_id=None,
               expected_attempt_id=None,expected_project_id=None,expected_role_contract=None,
               expected_intake_guard=None):
        # Opt-in bounded facade CAS: lock before reading current authority.
        if expected_intake_guard is not None and expected_attempt_id is None:
            raise ValueError('MCP_INTAKE_ATTEMPT_REQUIRED')
        if expected_attempt_id is None:
            return self._assign_existing(task_id, role_id, role_version,
                principal_id, allow_paid, now, provider_id, model_id)
        self.db.execute('BEGIN IMMEDIATE')
        try:
            if expected_intake_guard is not None:expected_intake_guard(self.db)
            self._assert_expected_project(task_id, expected_project_id)
            task = self.gateway.supervisor._task(task_id)
            if task['attempt_id'] != expected_attempt_id:
                raise ValueError('STALE_TASK_ATTEMPT')
            if (task['state'] != 'STARTED' or task['authority_state'] != 'VALID'
                    or task['authority_valid_until'] is None or
                    self.clock() >= task['authority_valid_until']):
                raise ValueError('CURRENT_ADMITTED_WRITER_REQUIRED')
            if expected_role_contract is not None:
                from task_center_role_contract import RoleContractResolver
                if type(expected_role_contract) is not RoleContractResolver or expected_role_contract.db is not self.db:raise ValueError('TASK_CONTRACT_UNKNOWN')
                planned=expected_role_contract.resolve_planned(self.tenant_id,task_id,expected_attempt_id,role_id,role_version,provider_id)
                self._audit(self._principal(),'ROLE_CONTRACT_PLANNED',task_id,
                    {k:planned[k] for k in ('contract_id','contract_version','contract_sha256','role_id','role_version','provider_id','required_categories','not_applicable')},self.clock())
            result = self._assign_existing(task_id, role_id, role_version,
                principal_id, allow_paid, now, provider_id, model_id,
                skip_policy_schema=expected_intake_guard is not None)
            self.db.commit()
            return result
        except Exception:
            self.db.rollback()
            raise

    def _assign_existing(self, task_id, role_id, role_version, principal_id,
               allow_paid=False, now=None, provider_id=None, model_id=None,
               skip_policy_schema=False):
        now=self.clock() if now is None else now
        self.gateway.assert_task_context(self.context,task_id)
        if self.db.execute('''SELECT 1 FROM sqlite_master WHERE type='table' AND
          name='execution_units' ''').fetchone() is not None and self.db.execute(
          '''SELECT 1 FROM execution_units WHERE tenant_id=? AND task_id=?''',(
          self.tenant_id,task_id)).fetchone() is not None:
            from execution_policy_gateway import ExecutionPolicyGateway
            ExecutionPolicyGateway(self.gateway,self.context,initialize=not skip_policy_schema).require_dispatch_ready(task_id)
        task=self.gateway.supervisor._task(task_id)
        role=self.db.execute('''SELECT * FROM role_templates WHERE tenant_id=?
          AND role_id=? AND version=? AND enabled=1''',
          (self.tenant_id,role_id,role_version)).fetchone()
        if role is None:raise ValueError('ACTIVE_ROLE_REQUIRED')
        if role['phase']=='EXECUTOR' and not role['writer_allowed']:
            raise ValueError('EXECUTOR_WRITER_PERMISSION_REQUIRED')
        held={r['phase'] for r in self.db.execute('''SELECT rt.phase FROM
          model_assignments a JOIN role_templates rt ON rt.tenant_id=a.tenant_id
          AND rt.role_id=a.role_id AND rt.version=a.role_version WHERE
          a.tenant_id=? AND a.task_id=? AND a.attempt_id=? AND
          a.principal_id=?''',(self.tenant_id,task_id,task['attempt_id'],
          principal_id))}
        if ((role['phase']=='EXECUTOR' and held.intersection({'REVIEWER','ACCEPTOR'}))
                or (role['phase'] in ('REVIEWER','ACCEPTOR') and
                    'EXECUTOR' in held)):
            raise ValueError('SELF_APPROVAL_FORBIDDEN')
        capabilities=set(json.loads(role['capabilities_json']))
        if (provider_id is None) != (model_id is None):
            raise ValueError('EXACT_MODEL_BINDING_PAIR_REQUIRED')
        candidates=[]
        for row in self.db.execute('''SELECT p.provider_id,p.price_state AS
          provider_price,m.model_id,m.price_state,m.capabilities_json,
          q.quota_state,q.quota_source,q.verified_at FROM
          model_providers p JOIN model_catalog m ON p.tenant_id=m.tenant_id
          AND p.provider_id=m.provider_id JOIN model_quota_status q ON
          q.tenant_id=p.tenant_id AND q.provider_id=p.provider_id
          WHERE p.tenant_id=? AND p.enabled=1
          AND m.enabled=1 AND p.circuit_state='CLOSED' ''',(self.tenant_id,)):
            if (provider_id is not None and
                    (row['provider_id'] != provider_id or
                     row['model_id'] != model_id)):
                continue
            if capabilities.issubset(set(json.loads(row['capabilities_json']))):
                qualified=self.db.execute('''SELECT state,quality_score,
                  duration_ms,retries,rework_count FROM model_evaluations
                  WHERE tenant_id=? AND provider_id=? AND model_id=? ORDER BY
                  observed_at DESC,evaluation_id DESC LIMIT 1''',(self.tenant_id,
                  row['provider_id'],row['model_id'])).fetchone()
                if qualified is None or qualified['state']!='QUALIFIED':
                    continue
                effective=(UNKNOWN if UNKNOWN in (row['price_state'],row['provider_price'])
                           else 'KNOWN_PAID' if 'KNOWN_PAID' in
                           (row['price_state'],row['provider_price']) else 'KNOWN_FREE')
                # Zero-new-spend policy: only attributable, currently verified
                # included/free quota can enter assignment.  The legacy
                # allow_paid input is retained for wire compatibility but does
                # not widen this gate.
                if (effective!='KNOWN_FREE' or row['quota_state']!='AVAILABLE'
                        or row['verified_at'] is None):continue
                item=dict(row);item['effective_price']=effective
                item['acceptance_penalty']=(qualified['retries']+
                  qualified['rework_count']+(1-qualified['quality_score'])*100+
                  qualified['duration_ms']/100000.0)
                candidates.append(item)
        if not candidates:raise ValueError('NO_AUTHORIZED_CAPABLE_MODEL')
        price_rank={'KNOWN_FREE':0,'KNOWN_PAID':1,UNKNOWN:2}
        candidates.sort(key=lambda x:(price_rank[x['effective_price']],
          x['acceptance_penalty'],x['provider_id'],x['model_id']))
        chosen=candidates[0]
        self.db.execute('''INSERT INTO model_assignments VALUES
          (?,?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,task_id,task['attempt_id'],
          role_id,role_version,_text(principal_id,'principal_id'),
          chosen['provider_id'],chosen['model_id'],'ASSIGNED',
          'QUALIFIED_FREE_FINAL_COST' if chosen['effective_price']=='KNOWN_FREE'
          else 'AUTHORIZED_QUALIFIED_FINAL_COST',now))
        self.db.execute('''INSERT OR IGNORE INTO role_instances VALUES
          (?,?,?,?,?,?,?,?,?)''',(self.tenant_id,principal_id,role_id,role_version,
          'IDLE','RUNNING',None,canonical({'state':'ASSIGNED','task_id':task_id,
          'attempt_id':task['attempt_id']}),now))
        self._audit(self._principal(),'ROLE_ASSIGNED',task_id,
          {'role_id':role_id,'role_version':role_version,
           'principal_id':principal_id,'attempt_id':task['attempt_id']},now)
        self.db.commit();return dict(provider_id=chosen['provider_id'],
          model_id=chosen['model_id'],reason='QUALIFIED_FREE_FINAL_COST' if
          chosen['effective_price']=='KNOWN_FREE' else
          'AUTHORIZED_QUALIFIED_FINAL_COST')

    def request_source_mac(self,metadata,row):
        identity={k:row[k] for k in ('tenant_id','request_id','task_id','attempt_id','role_id','provider_id','model_id','payload_sha256')}
        body=canonical({'domain':'model-request-source-v1','request':identity,'source':metadata})
        return hmac.new(self.master_key,body.encode('utf-8'),hashlib.sha256).hexdigest()

    def validate_registered_provenance(self,row,expected,principal):
        """Compare protected source and original audit to current host facts."""
        try:
            metadata=json.loads(row['source_metadata_json'])
            if hashlib.sha256(row['payload_json'].encode('utf-8')).hexdigest()!=row['payload_sha256']:
                raise ValueError('MCP_REGISTERED_REQUEST_PROVENANCE_REQUIRED')
            if not isinstance(metadata,dict) or metadata!={'kind':'MCP_REGISTERED_V1','principal_id':principal,'detail':expected}:
                raise ValueError('MCP_REGISTERED_REQUEST_PROVENANCE_REQUIRED')
            if not isinstance(row['source_metadata_mac'],str) or not hmac.compare_digest(row['source_metadata_mac'],self.request_source_mac(metadata,row)):
                raise ValueError('MCP_REGISTERED_REQUEST_PROVENANCE_REQUIRED')
            audits=self.db.execute("SELECT principal_id,detail_json FROM model_audit WHERE tenant_id=? AND action='MCP_REGISTERED_QUEUE' AND target_id=?",(row['tenant_id'],row['request_id'])).fetchall()
            if len(audits)!=1 or audits[0]['principal_id']!=principal or json.loads(audits[0]['detail_json'])!=expected:
                raise ValueError('MCP_REGISTERED_REQUEST_PROVENANCE_REQUIRED')
        except (TypeError,KeyError,ValueError):
            raise ValueError('MCP_REGISTERED_REQUEST_PROVENANCE_REQUIRED')

    def queue_request(self, task_id, role_id, messages, idempotency_key,
                      max_output_tokens=None,connection_id=None,now=None,
                      expected_attempt_id=None,expected_assignment_binding=None,
                      expected_project_id=None,expected_intake_guard=None,
                      registered_mcp_audit=None,dispatch_mode=None):
        if dispatch_mode is None:
            dispatch_mode='gateway-native' if self.gateway_runtime is not None else 'direct'
        if dispatch_mode not in ('direct','gateway-native'):
            raise ValueError('INVALID_DISPATCH_MODE')
        now=self.clock() if now is None else now
        self.gateway.assert_task_context(self.context,task_id)
        if self.db.execute('''SELECT 1 FROM sqlite_master WHERE type='table' AND
          name='execution_units' ''').fetchone() is not None and self.db.execute(
          '''SELECT 1 FROM execution_units WHERE tenant_id=? AND task_id=?''',(
          self.tenant_id,task_id)).fetchone() is not None:
            from execution_policy_gateway import ExecutionPolicyGateway
            ExecutionPolicyGateway(self.gateway,self.context).require_dispatch_ready(task_id)
        task=self.gateway.supervisor._task(task_id)
        if expected_attempt_id is not None and task['attempt_id'] != expected_attempt_id:
            raise ValueError('STALE_TASK_ATTEMPT')
        assignment=self.db.execute('''SELECT * FROM model_assignments WHERE
          tenant_id=? AND task_id=? AND attempt_id=? AND role_id=?''',
          (self.tenant_id,task_id,task['attempt_id'],role_id)).fetchone()
        if assignment is None:raise ValueError('MODEL_ASSIGNMENT_REQUIRED')
        role=self.db.execute('''SELECT phase,writer_allowed FROM role_templates
          WHERE tenant_id=? AND role_id=? AND version=? AND enabled=1''',(
          self.tenant_id,assignment['role_id'],assignment['role_version'])).fetchone()
        if role is None:raise ValueError('ACTIVE_ROLE_REQUIRED')
        if (role['phase']=='EXECUTOR' and not role['writer_allowed']):
            raise ValueError('CURRENT_WRITER_EXECUTOR_REQUIRED')
        provider=self.db.execute('''SELECT config_version,price_state,enabled,base_url
          FROM model_providers WHERE tenant_id=? AND provider_id=?''',(
          self.tenant_id,assignment['provider_id'])).fetchone()
        if provider is None or not provider['enabled']:
            raise ValueError('ACTIVE_PROVIDER_REQUIRED')
        module=self.db.execute('''SELECT * FROM module_settings WHERE tenant_id=?
          AND module_id='xuanjun.scheduler.kernel' ''',(self.tenant_id,)).fetchone()
        if module is not None and not module['enabled']:
            raise ValueError('MODULE_DISABLED')
        spec=self.db.execute('''SELECT goal,deliverables_json,acceptance_json
          FROM task_work_specs WHERE tenant_id=? AND task_id=?''',(
          self.tenant_id,task_id)).fetchone()
        if spec is None:raise ValueError('TASK_WORK_SPEC_REQUIRED')
        spec_body=canonical(dict(spec));spec_sha=hashlib.sha256(spec_body.encode()).hexdigest()
        limits=self.db.execute('''SELECT * FROM model_runtime_limits WHERE
          tenant_id=? AND provider_id=?''',(self.tenant_id,
          assignment['provider_id'])).fetchone()
        output_limit=(limits['max_output_tokens'] if limits is not None else 4096)
        if max_output_tokens is None:max_output_tokens=output_limit
        if type(max_output_tokens) is not int or not 1<=max_output_tokens<=output_limit:
            raise ValueError('OUTPUT_TOKEN_LIMIT_EXCEEDED')
        task_state=self.gateway.supervisor._task(task_id)
        if (task_state['authority_state']!='VALID' or
                task_state['authority_valid_until'] is None or
                not now<task_state['authority_valid_until']):
            raise ValueError('CURRENT_WRITER_AUTHORITY_REQUIRED')
        bindings=list(self.db.execute('''SELECT b.skill_id,b.skill_version,
          s.content_sha256,s.content_json,s.state FROM role_skill_bindings b JOIN approved_skills s
          ON s.tenant_id=b.tenant_id AND s.skill_id=b.skill_id AND
          s.skill_version=b.skill_version WHERE b.tenant_id=? AND b.role_id=?
          AND b.role_version=? AND b.status='APPROVED' ORDER BY b.skill_id''',(
          self.tenant_id,assignment['role_id'],assignment['role_version'])))
        if any(x['state']!='APPROVED' for x in bindings):
            raise ValueError('SKILL_REVOKED')
        skill_snapshot=[{'skill_id':x['skill_id'],'skill_version':x['skill_version'],
          'content_sha256':x['content_sha256'],'state':x['state']} for x in bindings]
        skill_sha=(hashlib.sha256(canonical(skill_snapshot).encode()).hexdigest()
                   if bindings else None)
        connection_version=None
        if connection_id is not None:
            if self.db.execute('''SELECT 1 FROM sqlite_master WHERE type='table'
              AND name='service_connections' ''').fetchone() is None:
                raise ValueError('CONNECTION_MANAGER_REQUIRED')
            connection=self.db.execute('''SELECT provider_id,config_version,status,purpose
              FROM service_connections WHERE tenant_id=? AND connection_id=?''',(
              self.tenant_id,connection_id)).fetchone()
            if (connection is None or connection['status']!='ACTIVE' or
                    connection['purpose']!='MODEL_INFERENCE' or
                    connection['provider_id']!=assignment['provider_id']):
                raise ValueError('ACTIVE_PROVIDER_CONNECTION_REQUIRED')
            connection_version=connection['config_version']
        approved=[{'skill_id':x['skill_id'],'skill_version':x['skill_version'],
          'content_sha256':x['content_sha256'],'content':json.loads(x['content_json'])}
          for x in bindings]
        outbound_messages=([{'role':'system','content':canonical(
          {'approved_skills':approved})}] if approved else [])+messages
        payload={'messages':outbound_messages};body=canonical(payload)
        digest=hashlib.sha256(body.encode()).hexdigest()
        identity={'tenant':self.tenant_id,'task':task_id,
          'attempt':task['attempt_id'],'role':role_id,
          'provider':assignment['provider_id'],'model':assignment['model_id'],
          'idempotency':idempotency_key}
        request_id=hashlib.sha256(canonical(identity).encode()).hexdigest()
        existing=self.db.execute('''SELECT * FROM model_requests
          WHERE tenant_id=? AND idempotency_key=?''',(self.tenant_id,idempotency_key)).fetchone()
        if existing:
            prior_mode=self.db.execute('SELECT 1 FROM model_gateway_dispatch WHERE tenant_id=? AND request_id=?',
                (self.tenant_id,existing['request_id'])).fetchone()
            if bool(prior_mode)!=(dispatch_mode=='gateway-native'):
                raise ValueError('IDEMPOTENCY_DISPATCH_CONFLICT')
            actual=(existing['task_id'],existing['attempt_id'],existing['role_id'],
              existing['provider_id'],existing['model_id'],existing['payload_sha256'])
            expected=(task_id,task['attempt_id'],role_id,
              assignment['provider_id'],assignment['model_id'],digest)
            if actual!=expected:raise ValueError('IDEMPOTENCY_CONFLICT')
            if expected_attempt_id is not None:
                old_binding = self.db.execute('''SELECT max_output_tokens,connection_id
                    FROM model_request_bindings WHERE tenant_id=? AND request_id=?''',
                    (self.tenant_id,existing['request_id'])).fetchone()
                if (old_binding is None or old_binding['max_output_tokens'] != max_output_tokens
                        or old_binding['connection_id'] != connection_id):
                    raise ValueError('IDEMPOTENCY_BINDING_CONFLICT')
            if registered_mcp_audit is not None:
                self.db.execute('BEGIN IMMEDIATE')
                try:
                    if expected_intake_guard is None:raise ValueError('MCP_REGISTERED_GUARD_REQUIRED')
                    fresh_assignment=self.db.execute('''SELECT * FROM model_assignments
                      WHERE tenant_id=? AND task_id=? AND attempt_id=? AND role_id=?''',
                      (self.tenant_id,task_id,expected_attempt_id,role_id)).fetchone()
                    fields=('role_version','principal_id','provider_id','model_id')
                    detail_fields={'role_version':'role_version','principal_id':'role_principal',
                      'provider_id':'provider_id','model_id':'model_id'}
                    if (expected_assignment_binding is None or fresh_assignment is None or
                        fresh_assignment['state']!='ASSIGNED' or
                        registered_mcp_audit.get('task_id')!=task_id or
                        registered_mcp_audit.get('attempt_id')!=expected_attempt_id or
                        registered_mcp_audit.get('role_id')!=role_id or
                        registered_mcp_audit.get('project_id')!=expected_project_id or
                        any(fresh_assignment[k]!=expected_assignment_binding[k] or
                            fresh_assignment[k]!=registered_mcp_audit.get(detail_fields[k])
                            for k in fields)):
                        raise ValueError('MCP_DUPLICATE_ASSIGNMENT_CHANGED')
                    expected_intake_guard(self.db)
                    self._assert_expected_project(task_id,expected_project_id)
                    current=self.gateway.supervisor._task(task_id)
                    if (current['attempt_id']!=expected_attempt_id or current['state']!='STARTED' or
                        current['authority_state']!='VALID' or current['authority_valid_until'] is None or
                        self.clock()>=current['authority_valid_until'] or
                        any(current[k]!=task_state[k] for k in ('authority_caller_id','fence','epoch'))):
                        raise ValueError('WRITER_CHANGED_BEFORE_QUEUE_COMMIT')
                    locked=self.db.execute('''SELECT r.*,b.source_metadata_json,b.source_metadata_mac
                      FROM model_requests r JOIN model_request_bindings b ON b.tenant_id=r.tenant_id
                      AND b.request_id=r.request_id WHERE r.tenant_id=? AND r.request_id=?''',
                      (self.tenant_id,existing['request_id'])).fetchone()
                    if locked is None:raise ValueError('MCP_REGISTERED_REQUEST_PROVENANCE_REQUIRED')
                    self.validate_registered_provenance(locked,registered_mcp_audit,self._principal())
                    existing=locked
                    self.db.commit()
                except Exception:self.db.rollback();raise
            return {'request_id':existing['request_id'],'state':existing['state'],
                    'duplicate':True}
        checkpoint=canonical({'goal':'execute assigned role','input_version':
          task.get('spec_sha256',UNKNOWN),'done':[],'pending':['MODEL_RESULT'],
          'evidence':[]})
        expected_input=max(1,len(body.encode('utf-8'))//4)
        self.db.execute('BEGIN IMMEDIATE')
        try:
            if expected_intake_guard is not None:expected_intake_guard(self.db)
            self._assert_expected_project(task_id, expected_project_id)
            fresh_provider=self.db.execute('''SELECT config_version,enabled,
              base_url FROM model_providers WHERE tenant_id=? AND provider_id=?''',
              (self.tenant_id,assignment['provider_id'])).fetchone()
            if (fresh_provider is None or not fresh_provider['enabled'] or
                    fresh_provider['config_version']!=provider['config_version'] or
                    fresh_provider['base_url']!=provider['base_url']):
                raise ValueError('PROVIDER_CHANGED_BEFORE_QUEUE_COMMIT')
            if dispatch_mode=='gateway-native':
                if connection_id is not None:raise ValueError('GATEWAY_CONNECTION_CREDENTIAL_FORBIDDEN')
                _credential=None;credential_version=None
                credential_generation=0;credential_fingerprint='GATEWAY_NATIVE_NO_TC_SECRET'
            else:
                (_credential,credential_version,credential_generation,
                 credential_fingerprint)=(
                  self._binding_credential(assignment['provider_id'],connection_id,
                    fresh_provider['base_url'],now))
            if connection_id and credential_version!=connection_version:
                raise ValueError('CONNECTION_CHANGED_BEFORE_QUEUE_COMMIT')
            if expected_assignment_binding is not None:
                fresh_assignment = self.db.execute('''SELECT * FROM model_assignments
                    WHERE tenant_id=? AND task_id=? AND attempt_id=? AND role_id=?''',
                    (self.tenant_id,task_id,task['attempt_id'],role_id)).fetchone()
                binding_fields = ('role_version','principal_id','provider_id','model_id')
                if (fresh_assignment is None or any(
                        fresh_assignment[key] != expected_assignment_binding[key]
                        or fresh_assignment[key] != assignment[key]
                        for key in binding_fields) or
                        (expected_intake_guard is not None and
                         fresh_assignment['state']!='ASSIGNED')):
                    raise ValueError('ASSIGNMENT_CHANGED_BEFORE_QUEUE_COMMIT')
            if expected_attempt_id is not None:
                current = self.gateway.supervisor._task(task_id)
                if current['attempt_id'] != expected_attempt_id:
                    raise ValueError('STALE_TASK_ATTEMPT')
                fields = ('attempt_id','state','authority_state','authority_caller_id',
                          'fence','epoch','authority_valid_until')
                if (any(current[key] != task_state[key] for key in fields) or
                        current['state'] != 'STARTED' or
                        current['authority_state'] != 'VALID' or
                        current['authority_valid_until'] is None or
                        self.clock() >= current['authority_valid_until']):
                    raise ValueError('WRITER_CHANGED_BEFORE_QUEUE_COMMIT')
            self.db.execute('''INSERT INTO model_requests VALUES
              (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,request_id,
              _text(idempotency_key,'idempotency_key'),task_id,task['attempt_id'],
              role_id,assignment['provider_id'],assignment['model_id'],'QUEUED',body,
              digest,0,now,None,None,None,None,None,checkpoint,0,now,now))
            self.db.execute('''INSERT INTO model_request_bindings(
              tenant_id,request_id,provider_config_version,connection_id,
              connection_config_version,credential_generation,
              credential_fingerprint,
              expected_input_tokens,max_output_tokens,
              allow_paid,writer_principal,writer_fence,writer_epoch,
              writer_valid_until,skill_snapshot_sha256,work_spec_sha256,
              module_version) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',(
              self.tenant_id,request_id,
              provider['config_version'],connection_id,connection_version,
              credential_generation,credential_fingerprint,expected_input,
              max_output_tokens,int(assignment['reason']!='QUALIFIED_FREE_FINAL_COST'),
              task_state['authority_caller_id'],task_state['fence'],task_state['epoch'],
              task_state['authority_valid_until'],skill_sha,spec_sha,
              module['version'] if module else 'legacy-test-only'))
            source={'kind':'MCP_REGISTERED_V1','principal_id':self._principal(),'detail':registered_mcp_audit} if registered_mcp_audit is not None else {'kind':'MODEL_DIRECT_V1'}
            source_row={'tenant_id':self.tenant_id,'request_id':request_id,'task_id':task_id,
              'attempt_id':task['attempt_id'],'role_id':role_id,'provider_id':assignment['provider_id'],
              'model_id':assignment['model_id'],'payload_sha256':digest}
            self.db.execute('UPDATE model_request_bindings SET source_metadata_json=?,source_metadata_mac=? WHERE tenant_id=? AND request_id=?',
              (canonical(source),self.request_source_mac(source,source_row),self.tenant_id,request_id))
            if registered_mcp_audit is not None:
                if expected_intake_guard is None or expected_attempt_id is None:
                    raise ValueError('MCP_REGISTERED_GUARD_REQUIRED')
                self._audit(self._principal(),'MCP_REGISTERED_QUEUE',request_id,
                  registered_mcp_audit,now)
            if dispatch_mode=='gateway-native':
                mark_request(self.db,self.tenant_id,request_id)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return {'request_id':request_id,'state':'QUEUED','duplicate':False}

    def _assert_expected_project(self, task_id, expected_project_id):
        if expected_project_id is None:return
        row = self.db.execute('''SELECT project_id FROM gateway_task_metadata
            WHERE tenant_id=? AND task_id=?''',
            (self.tenant_id,task_id)).fetchone()
        if row is None or row['project_id'] != expected_project_id:
            raise ValueError('PROJECT_TASK_NOT_VISIBLE')

    def _cancel_principal(self, expected_task_id, expected_attempt_id):
        # Canonical main-chain authorization for cancel (Owner decision
        # 2026-11-14): the legacy admin surface is unchanged, and a real
        # authenticated subject may cancel only when the call is scoped to
        # the exact task/attempt to which it is CURRENTLY BOUND in the
        # canonical model_assignments ledger (the same binding table that
        # task_assign_role writes).  Tenant scoping comes from the verified
        # context; project/attempt/duplicate checks below stay untouched.
        # Unscoped cancel and any unbound principal keep raising
        # MODEL_ADMIN_REQUIRED; nothing here mints or fakes admin identity.
        principal = self._principal()
        if principal.startswith('admin:'):
            return principal
        if expected_task_id is None or expected_attempt_id is None:
            raise ValueError('MODEL_ADMIN_REQUIRED')
        bound = self.db.execute('''SELECT 1 FROM model_assignments WHERE
            tenant_id=? AND task_id=? AND attempt_id=? AND principal_id=?''',
            (self.tenant_id,expected_task_id,expected_attempt_id,
             principal)).fetchone()
        if bound is None:
            raise ValueError('MODEL_ADMIN_REQUIRED')
        return principal

    def request_cancel(self, request_id, now=None, expected_task_id=None,
                       expected_attempt_id=None, expected_project_id=None):
        principal=self._cancel_principal(expected_task_id,expected_attempt_id);now=self.clock() if now is None else now
        self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            if expected_task_id is not None:
                self._assert_expected_project(expected_task_id, expected_project_id)
                task = self.gateway.supervisor._task(expected_task_id)
                if task['attempt_id'] != expected_attempt_id:
                    raise ValueError('STALE_TASK_ATTEMPT')
                scoped = self.db.execute('''SELECT 1 FROM model_requests WHERE
                    tenant_id=? AND task_id=? AND attempt_id=? AND request_id=?''',
                    (self.tenant_id,expected_task_id,expected_attempt_id,request_id)).fetchone()
                if scoped is None:raise ValueError('REQUEST_NOT_VISIBLE')
            row=self.db.execute('''SELECT state FROM model_requests WHERE
              tenant_id=? AND request_id=?''',(self.tenant_id,request_id)).fetchone()
            if row is None:raise KeyError(request_id)
            if row['state'] in ('QUEUED','RETRY_WAIT'):
                state='CANCELLED'
            elif row['state']=='RUNNING':state='RUNNING'
            else:raise ValueError('REQUEST_ALREADY_TERMINAL')
            self.db.execute('''UPDATE model_requests SET cancel_requested=1,
              state=?,error_kind=CASE WHEN ?='CANCELLED' THEN
              'CANCELLED_BEFORE_CALL' ELSE error_kind END,updated_at=? WHERE
              tenant_id=? AND request_id=?''',(state,state,now,self.tenant_id,
              request_id))
            self.db.execute('''UPDATE role_instances SET state=CASE WHEN
              ?='CANCELLED' THEN 'IDLE' ELSE state END,last_checkpoint_json=?,
              updated_at=? WHERE tenant_id=? AND current_request_id=?''',(
              state,canonical({'state':state,'reason':'CANCEL_REQUESTED'}),now,
              self.tenant_id,request_id))
            self._audit(principal,'REQUEST_CANCEL',request_id,
                        {'resulting_state':state},now)
        return {'request_id':request_id,'state':state,
                'cancel_requested':True}

    def query_provider_reconciliation(self, request_id, kind, query_adapter,
                                      now=None):
        """Ask a trusted provider-specific status adapter and sign its reply.

        This method is intentionally absent from the admin HTTP/MCP actions.
        The adapter must perform a provider status/query operation, not a new
        inference call, and the returned receipt remains bound to the frozen
        request payload and provider/connection configuration.
        """
        self._admin();now=self.clock() if now is None else now
        if kind not in ('PROVIDER_QUOTA_AVAILABILITY','PROVIDER_RESULT_QUERY'):
            raise ValueError('PROVIDER_RECONCILIATION_QUERY_KIND_REQUIRED')
        if query_adapter is None or not callable(
                getattr(query_adapter,'query_request',None)):
            raise ValueError('TRUSTED_PROVIDER_QUERY_ADAPTER_REQUIRED')
        authority_id=getattr(query_adapter,'authority_id',None)
        if (not isinstance(authority_id,str) or not authority_id or
                len(authority_id)>128):
            raise ValueError('PROVIDER_QUERY_AUTHORITY_ID_REQUIRED')
        def read_binding():
            return self.db.execute('''SELECT r.*,b.provider_config_version,
              b.connection_id,b.connection_config_version,
              b.credential_generation,b.credential_fingerprint,p.base_url,
              p.config_version AS current_provider_config_version,
              p.enabled AS provider_enabled FROM model_requests r JOIN
              model_request_bindings b ON b.tenant_id=r.tenant_id AND
              b.request_id=r.request_id LEFT JOIN model_providers p ON
              p.tenant_id=r.tenant_id AND p.provider_id=r.provider_id WHERE
              r.tenant_id=? AND r.request_id=?''',
              (self.tenant_id,request_id)).fetchone()
        def binding_identity(row):
            if (row['current_provider_config_version'] is None or
                    not row['provider_enabled'] or
                    row['current_provider_config_version']!=
                    row['provider_config_version']):
                return None
            try:
                _secret,version,generation,fingerprint=self._binding_credential(
                  row['provider_id'],row['connection_id'],row['base_url'],now)
            except ValueError:return None
            if ((row['connection_id'] and version!=
                    row['connection_config_version']) or
                    (not row['connection_id'] and
                     row['connection_config_version'] is not None) or
                    generation!=row['credential_generation'] or
                    fingerprint!=row['credential_fingerprint']):
                return None
            return fingerprint
        def hold_changed(row):
            config_changed=(row['current_provider_config_version'] is None or
              not row['provider_enabled'] or
              row['current_provider_config_version']!=
              row['provider_config_version'])
            reason=('PROVIDER_CONFIG_CHANGED_HOLD' if config_changed else
                    'PROVIDER_CREDENTIAL_CHANGED_HOLD')
            self.db.execute('''UPDATE model_requests SET state='HOLD',
              error_kind=?,lease_owner=NULL,
              lease_until=NULL,updated_at=? WHERE tenant_id=? AND request_id=?
              AND state IN ('FAILED','UNKNOWN','RETRY_WAIT')''',(reason,now,
              self.tenant_id,request_id))
            self._audit(self._principal(),reason,
              request_id,{'frozen_provider_config_version':
              row['provider_config_version'],'current_provider_config_version':
              row['current_provider_config_version'],'connection_id':
              row['connection_id'],'frozen_connection_config_version':
              row['connection_config_version']},now)
            return reason
        self.db.execute('BEGIN IMMEDIATE')
        try:
            row=read_binding()
            if row is None:raise KeyError(request_id)
            required_state=('FAILED' if kind=='PROVIDER_QUOTA_AVAILABILITY'
                            else UNKNOWN)
            if row['state']!=required_state:
                raise ValueError('PROVIDER_RECONCILIATION_QUERY_STATE_REQUIRED')
            credential_identity=binding_identity(row)
            if credential_identity is None:
                reason=hold_changed(row);self.db.commit()
                raise ValueError(reason)
            query_snapshot=(row['provider_config_version'],row['base_url'],
              row['connection_id'],row['connection_config_version'],
              row['credential_generation'],credential_identity)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        try:
            secret,version,actual_generation,actual_identity=(
              self._binding_credential(
              row['provider_id'],row['connection_id'],row['base_url'],now)
            )
            if (actual_generation!=row['credential_generation'] or
                    actual_identity!=credential_identity or
                    (row['connection_id'] and
                     version!=row['connection_config_version'])):
                raise ValueError('PROVIDER_QUERY_CREDENTIAL_CHANGED')
        except ValueError:
            self.db.execute('BEGIN IMMEDIATE')
            changed=read_binding()
            changed_identity=(binding_identity(changed)
                              if changed is not None else None)
            changed_snapshot=((changed['provider_config_version'],
              changed['base_url'],changed['connection_id'],
              changed['connection_config_version'],
              changed['credential_generation'],changed_identity)
              if changed is not None else None)
            if changed_snapshot!=query_snapshot:
                reason=(hold_changed(changed) if changed is not None else
                        'PROVIDER_CONFIG_CHANGED_HOLD')
                self.db.commit()
                raise ValueError(reason)
            self.db.rollback();raise
        query=query_adapter.query_request({'base_url':row['base_url'],
          'credential':secret,'kind':kind,'request_id':request_id,
          'task_id':row['task_id'],'attempt_id':row['attempt_id'],
          'provider_id':row['provider_id'],'model_id':row['model_id'],
          'payload_sha256':row['payload_sha256']})
        if (not isinstance(query,dict) or set(query)!=
                {'provider_request_id','available','result'} or
                not isinstance(query['provider_request_id'],str) or
                not query['provider_request_id'] or
                query['provider_request_id']==UNKNOWN or
                query['available'] is not True):
            raise ValueError('AUTHORITATIVE_PROVIDER_QUERY_REQUIRED')
        if kind=='PROVIDER_QUOTA_AVAILABILITY' and query['result'] is not None:
            raise ValueError('AVAILABILITY_QUERY_HAS_NO_RESULT')
        if kind=='PROVIDER_RESULT_QUERY' and query['result'] is None:
            raise ValueError('RESULT_QUERY_RESULT_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            row=read_binding()
            current_identity=binding_identity(row) if row is not None else None
            current_snapshot=(row['provider_config_version'],row['base_url'],
              row['connection_id'],row['connection_config_version'],
              row['credential_generation'],current_identity) if row is not None else None
            if current_snapshot!=query_snapshot:
                reason=(hold_changed(row) if row is not None else
                        'PROVIDER_CONFIG_CHANGED_HOLD')
                self.db.commit()
                raise ValueError(reason)
            body={'schema':1,'kind':kind,'tenant_id':self.tenant_id,
              'request_id':request_id,'task_id':row['task_id'],
              'attempt_id':row['attempt_id'],'provider_id':row['provider_id'],
              'provider_config_version':row['provider_config_version'],
              'connection_id':row['connection_id'],
              'connection_config_version':row['connection_config_version'],
              'credential_generation':row['credential_generation'],
              'credential_identity':current_identity,
              'model_id':row['model_id'],'payload_sha256':row['payload_sha256'],
              'provider_request_id':query['provider_request_id'],
              'authority_id':authority_id,
              'observed_at':now,'expires_at':now+600,'result':query['result']}
            token=issue_provider_reconciliation_receipt(self.master_key,body)
            self._audit(self._principal(),'PROVIDER_RECONCILIATION_QUERY',
              request_id,{'kind':kind,'provider_id':row['provider_id'],
              'provider_config_version':row['provider_config_version'],
              'authority_id':authority_id,
              'provider_receipt_sha256':hashlib.sha256(
                token.encode('utf-8')).hexdigest()},now)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return token

    def reconcile_request(self, request_id, provider_receipt, now=None,
                          expected_task_id=None, expected_attempt_id=None,
                          expected_project_id=None):
        """Consume one signed provider-query receipt without replaying work."""
        principal=self._admin();now=self.clock() if now is None else now
        receipt=verify_provider_reconciliation_receipt(
            self.master_key,provider_receipt,now)
        receipt_sha=hashlib.sha256(
            provider_receipt.encode('utf-8')).hexdigest()
        self.db.execute('BEGIN IMMEDIATE')
        try:
            row=self.db.execute('''SELECT r.*,b.provider_config_version,
              b.connection_id,b.connection_config_version,
              b.credential_generation,b.credential_fingerprint,b.writer_principal,
              b.writer_fence,b.writer_epoch,p.config_version AS
              current_provider_config_version,p.base_url,p.enabled AS
              provider_enabled FROM model_requests r JOIN
              model_request_bindings b ON b.tenant_id=r.tenant_id AND
              b.request_id=r.request_id LEFT JOIN model_providers p ON
              p.tenant_id=r.tenant_id AND p.provider_id=r.provider_id WHERE
              r.tenant_id=? AND
              r.request_id=?''',(self.tenant_id,request_id)).fetchone()
            if row is None:raise KeyError(request_id)
            if expected_task_id is not None:
                self._assert_expected_project(expected_task_id,
                                              expected_project_id)
                if (row['task_id']!=expected_task_id or
                        row['attempt_id']!=expected_attempt_id):
                    raise ValueError('REQUEST_RECONCILIATION_BINDING_MISMATCH')
            expected={'tenant_id':self.tenant_id,'request_id':request_id,
              'task_id':row['task_id'],'attempt_id':row['attempt_id'],
              'provider_id':row['provider_id'],
              'provider_config_version':row['provider_config_version'],
              'connection_id':row['connection_id'],
              'connection_config_version':row['connection_config_version'],
              'credential_generation':row['credential_generation'],
              'credential_identity':row['credential_fingerprint'],
              'model_id':row['model_id'],
              'payload_sha256':row['payload_sha256']}
            if any(receipt[key]!=value for key,value in expected.items()):
                raise ValueError('PROVIDER_RECONCILIATION_BINDING_MISMATCH')
            outcome=('NO_SIDE_EFFECT' if receipt['kind']==
                     'PROVIDER_QUOTA_AVAILABILITY' else 'RESULT_RECOVERED')
            recovered_result=receipt['result'];result_json=None;result_sha=None
            if outcome=='RESULT_RECOVERED':
                if (not isinstance(recovered_result,dict) or
                        set(recovered_result)!=
                        {'content','usage','provider_request_id'} or
                        not isinstance(recovered_result['content'],str) or
                        not recovered_result['content'] or
                        recovered_result['provider_request_id']!=
                        receipt['provider_request_id']):
                    raise ValueError('EXACT_RECOVERED_RESULT_REQUIRED')
                usage=recovered_result['usage']
                if (not isinstance(usage,dict) or not {'input_tokens','output_tokens','total_tokens'}.issubset(usage) or
                        set(usage)-{'input_tokens','output_tokens','total_tokens','cached_tokens','reasoning_tokens'} or
                        any(type(usage[key]) is not int or usage[key]<0
                            for key in ('input_tokens','output_tokens','total_tokens')) or
                        usage['total_tokens']!=usage['input_tokens']+
                        usage['output_tokens']):
                    raise ValueError('EXACT_RECOVERED_USAGE_REQUIRED')
                result_json=canonical(recovered_result)
                result_sha=hashlib.sha256(
                    result_json.encode('utf-8')).hexdigest()
            prior=self.db.execute('''SELECT * FROM
              model_request_reconciliations WHERE tenant_id=? AND request_id=?
              AND attempt_number=?''',(self.tenant_id,request_id,
              row['attempts'])).fetchone()
            if prior is not None:
                if (prior['outcome']!=outcome or
                        prior['evidence_ref']!=receipt_sha or
                        prior['result_sha256']!=result_sha):
                    raise ValueError('REQUEST_RECONCILIATION_CONFLICT')
                self.db.rollback()
                return {'request_id':request_id,'state':row['state'],
                        'outcome':outcome,'duplicate':True,
                        'attempt_number':row['attempts']}
            credential_current=False
            try:
                (_secret,version,current_generation,current_fingerprint)=(
                  self._binding_credential(
                  row['provider_id'],row['connection_id'],row['base_url'],now)
                )
                credential_current=(current_fingerprint==
                  row['credential_fingerprint'] and
                  current_generation==row['credential_generation'] and
                  (not row['connection_id'] or version==
                   row['connection_config_version']))
            except ValueError:pass
            config_current=not (row['current_provider_config_version'] is None or
                    not row['provider_enabled'] or
                    row['current_provider_config_version']!=
                    row['provider_config_version'])
            if not config_current or not credential_current:
                reason=('PROVIDER_CONFIG_CHANGED_HOLD' if not config_current else
                        'PROVIDER_CREDENTIAL_CHANGED_HOLD')
                self.db.execute('''UPDATE model_requests SET state='HOLD',
                  error_kind=?,lease_owner=NULL,
                  lease_until=NULL,updated_at=? WHERE tenant_id=? AND
                  request_id=? AND state IN ('FAILED','UNKNOWN','RETRY_WAIT')''',
                  (reason,now,self.tenant_id,request_id))
                self._audit(principal,reason,request_id,
                  {'frozen_provider_config_version':row['provider_config_version'],
                   'current_provider_config_version':
                   row['current_provider_config_version'],'connection_id':
                   row['connection_id'],'frozen_connection_config_version':
                   row['connection_config_version']},now)
                self.db.commit()
                raise ValueError(reason)
            if receipt['observed_at']<=row['updated_at']:
                raise ValueError('POST_FAILURE_PROVIDER_RECEIPT_REQUIRED')
            task=self.gateway.supervisor._task(row['task_id'])
            if (task['attempt_id']!=row['attempt_id'] or
                    task['authority_state']!='VALID' or
                    task['authority_valid_until'] is None or
                    not now<task['authority_valid_until'] or
                    task['authority_caller_id']!=row['writer_principal'] or
                    task['fence']!=row['writer_fence'] or
                    task['epoch']!=row['writer_epoch']):
                raise ValueError('CURRENT_REQUEST_AUTHORITY_REQUIRED')
            if outcome=='NO_SIDE_EFFECT':
                if (row['state']!='FAILED' or
                        row['error_kind'] not in ('AUTH','BILLING') or
                        recovered_result is not None):
                    raise ValueError('PROVEN_NO_SIDE_EFFECT_FAILURE_REQUIRED')
                state='RETRY_WAIT';error='RECONCILED_NO_SIDE_EFFECT'
                next_attempt_at=now
            else:
                if row['state']!=UNKNOWN or result_json is None:
                    raise ValueError('UNKNOWN_REQUEST_AND_RESULT_REQUIRED')
                state='SUCCEEDED';error='RECOVERED_PROVIDER_RESULT'
                next_attempt_at=row['next_attempt_at']
            assignment=self.db.execute('''SELECT principal_id FROM
              model_assignments WHERE tenant_id=? AND task_id=? AND
              attempt_id=? AND role_id=?''',(self.tenant_id,row['task_id'],
              row['attempt_id'],row['role_id'])).fetchone()
            if assignment is None:
                raise ValueError('CURRENT_REQUEST_ASSIGNMENT_REQUIRED')
            instance=self.db.execute('''SELECT desired_state FROM role_instances
              WHERE tenant_id=? AND instance_id=? AND current_request_id=?''',(
              self.tenant_id,assignment['principal_id'],request_id)).fetchone()
            if instance is None:
                raise ValueError('REQUEST_INSTANCE_BINDING_CHANGED')
            instance_state=('STOPPED' if instance['desired_state']=='STOPPED'
                            else 'IDLE')
            next_current=(request_id if outcome=='NO_SIDE_EFFECT' else None)
            checkpoint=canonical({'state':state,'request_id':request_id,
              'reconciliation':outcome,
              'checkpoint':'SAME_REQUEST_SAME_ATTEMPT'})
            changed_instance=self.db.execute('''UPDATE role_instances SET
              state=?,current_request_id=?,last_checkpoint_json=?,updated_at=?
              WHERE tenant_id=? AND instance_id=? AND current_request_id=?''',(
              instance_state,next_current,checkpoint,now,self.tenant_id,
              assignment['principal_id'],request_id)).rowcount
            if changed_instance!=1:
                raise ValueError('REQUEST_INSTANCE_BINDING_CHANGED')
            self.db.execute('''INSERT INTO model_request_reconciliations
              VALUES (?,?,?,?,?,?,?)''',(self.tenant_id,request_id,
              row['attempts'],outcome,receipt_sha,result_sha,now))
            changed=self.db.execute('''UPDATE model_requests SET state=?,
              result_json=?,error_kind=?,next_attempt_at=?,lease_owner=NULL,
              lease_until=NULL,updated_at=? WHERE tenant_id=? AND request_id=?
              AND state=? AND attempts=?''',(state,result_json,error,
              next_attempt_at,now,self.tenant_id,request_id,row['state'],
              row['attempts'])).rowcount
            if changed!=1:raise ValueError('REQUEST_RECONCILIATION_CAS_FAILED')
            if outcome=='RESULT_RECOVERED':
                usage=recovered_result['usage']
                from task_finance_metering import runtime_observe,history
                previous=[(i,b) for i,b in history(self,row['task_id'],'USAGE') if
                  b['request_id']==request_id and b['attempt_number']==row['attempts'] and b['final']]
                replaced={b['supersedes'] for _,b in previous}
                head=next((i for i,b in previous if i not in replaced),None)
                metadata=dict(recovered_result,usageVersion='recovered:'+receipt_sha,
                  usageSourceRef='signed-provider-receipt:'+receipt_sha,usageSupersedes=head)
                runtime_observe(self,row,row['attempts'],metadata,'RECOVERED_RESULT','DIRECT')
                self.db.execute('''UPDATE model_usage_attempts SET
                  input_tokens=?,output_tokens=?,cached_tokens=?,reasoning_tokens=?,cost_state=?,cost_value=NULL,
                  outcome='RECOVERED_RESULT',observed_at=? WHERE tenant_id=?
                  AND request_id=? AND attempt_number=?''',(
                  usage['input_tokens'],usage['output_tokens'],
                  usage.get('cached_tokens') if type(usage.get('cached_tokens')) is int and usage['cached_tokens']>=0 else None,
                  usage.get('reasoning_tokens') if type(usage.get('reasoning_tokens')) is int and usage['reasoning_tokens']>=0 else None,UNKNOWN,now,
                  self.tenant_id,request_id,row['attempts']))
            else:
                self.db.execute('''INSERT OR REPLACE INTO model_quota_status
                  VALUES (?,?,?,?,?,?,?)''',(self.tenant_id,row['provider_id'],
                  'AVAILABLE','SIGNED_PROVIDER_AVAILABILITY:'+receipt_sha,
                  receipt['observed_at'],None,now))
            self._audit(principal,'REQUEST_RECONCILE',request_id,
                        {'attempt_number':row['attempts'],'outcome':outcome,
                         'provider_receipt_sha256':receipt_sha,
                         'result_sha256':result_sha},now)
            self.db.commit()
        except Exception:
            self.db.rollback();raise
        return {'request_id':request_id,'state':state,'outcome':outcome,
                'duplicate':False,'attempt_number':row['attempts']}

    def _reserve_call_locked(self,provider_id,model_id,request_id,task_id,
                             attempt_number,input_tokens,output_tokens,
                             allow_paid,config_version,now,
                             require_qualified=False,
                             allow_unverified_free_probe=False):
        """One transactional gate shared by benchmark and queued calls."""
        provider=self.db.execute('''SELECT * FROM model_providers WHERE
          tenant_id=? AND provider_id=?''',(self.tenant_id,provider_id)).fetchone()
        model=self.db.execute('''SELECT * FROM model_catalog WHERE tenant_id=?
          AND provider_id=? AND model_id=?''',(self.tenant_id,provider_id,
          model_id)).fetchone()
        limits=self.db.execute('''SELECT * FROM model_runtime_limits WHERE
          tenant_id=? AND provider_id=?''',(self.tenant_id,provider_id)).fetchone()
        quota=self.db.execute('''SELECT * FROM model_quota_status WHERE
          tenant_id=? AND provider_id=?''',(self.tenant_id,provider_id)).fetchone()
        if provider is None or model is None or not provider['enabled'] or not model['enabled']:
            raise ValueError('ACTIVE_MODEL_REQUIRED')
        effective=(UNKNOWN if UNKNOWN in (provider['price_state'],model['price_state'])
          else 'KNOWN_PAID' if 'KNOWN_PAID' in
          (provider['price_state'],model['price_state']) else 'KNOWN_FREE')
        free_probe=(allow_unverified_free_probe and not require_qualified and
          task_id.startswith('BENCHMARK:') and not allow_paid and
          effective=='KNOWN_FREE' and provider['retry_limit']==0)
        if require_qualified:
            evaluation=self.db.execute('''SELECT state FROM model_evaluations
              WHERE tenant_id=? AND provider_id=? AND model_id=? ORDER BY
              observed_at DESC,evaluation_id DESC LIMIT 1''',(self.tenant_id,
              provider_id,model_id)).fetchone()
            if evaluation is None or evaluation['state']!='QUALIFIED':
                raise ValueError('MODEL_QUALIFICATION_NOT_CURRENT_HOLD')
        if provider['config_version']!=config_version:
            raise ValueError('PROVIDER_CONFIG_CHANGED_REQUEUE_REQUIRED')
        if (quota is None or quota['quota_state']==UNKNOWN) and not free_probe:
            raise ValueError('PROVIDER_QUOTA_UNKNOWN_HOLD')
        if quota is not None and quota['quota_state']=='EXHAUSTED':
            raise ValueError('PROVIDER_QUOTA_EXHAUSTED_HOLD')
        if (not free_probe and (quota['quota_state']!='AVAILABLE' or
                quota['verified_at'] is None)):
            raise ValueError('PROVIDER_QUOTA_UNAVAILABLE_HOLD')
        if (not free_probe and
                now-quota['verified_at']>QUOTA_VERIFICATION_MAX_AGE_SECONDS):
            raise ValueError('PROVIDER_QUOTA_VERIFICATION_STALE_HOLD')
        if provider['circuit_state']=='OPEN' and (provider['next_probe_at'] is None or
                                                  provider['next_probe_at']>now):
            raise ValueError('CIRCUIT_OPEN')
        if effective==UNKNOWN:
            raise ValueError('UNKNOWN_PRICE_HOLD')
        if effective=='KNOWN_PAID':
            raise ValueError('PAID_MODEL_DISABLED_BY_ZERO_NEW_SPEND_POLICY')
        if limits is None:
            tpm_limit=max(1,provider['rate_limit_per_min']*8192)
            output_limit=4096;tenant_budget=None;task_budget=None
        else:
            tpm_limit=limits['tpm_limit'];output_limit=limits['max_output_tokens']
            tenant_budget=limits['tenant_budget'];task_budget=limits['task_budget']
        if output_tokens>output_limit:raise ValueError('OUTPUT_TOKEN_LIMIT_EXCEEDED')
        recent=self.db.execute('''SELECT COUNT(*) AS calls,
          COALESCE(SUM(input_tokens+output_tokens),0) AS tokens FROM
          model_call_reservations WHERE tenant_id=? AND provider_id=? AND
          created_at>?''',(self.tenant_id,provider_id,now-60)).fetchone()
        if recent['calls']>=provider['rate_limit_per_min']:
            raise ValueError('LOCAL_RPM_LIMIT')
        if recent['tokens']+input_tokens+output_tokens>tpm_limit:
            raise ValueError('LOCAL_TPM_LIMIT')
        running=self.db.execute('''SELECT COUNT(*) FROM model_call_reservations
          WHERE tenant_id=? AND provider_id=? AND state='ACTIVE' ''',(
          self.tenant_id,provider_id)).fetchone()[0]
        if running>=provider['concurrency_limit']:
            raise ValueError('LOCAL_CONCURRENCY_LIMIT')
        if effective==UNKNOWN:
            cost_state=UNKNOWN;reserved=None
        elif effective=='KNOWN_FREE':cost_state='KNOWN_ZERO';reserved=0.0
        elif model['input_unit_cost'] is None or model['output_unit_cost'] is None:
            cost_state=UNKNOWN;reserved=None
        else:
            cost_state='KNOWN';reserved=(input_tokens*model['input_unit_cost']+
                                         output_tokens*model['output_unit_cost'])
        if cost_state==UNKNOWN and (tenant_budget is not None or task_budget is not None):
            raise ValueError('UNKNOWN_COST_BUDGET_HOLD')
        known_tenant=self.db.execute('''SELECT COALESCE(SUM(reserved_cost),0)
          FROM model_call_reservations WHERE tenant_id=? AND
          cost_state IN ('KNOWN','KNOWN_ZERO') AND state IN ('ACTIVE','SETTLED')''',
          (self.tenant_id,)).fetchone()[0]
        known_task=self.db.execute('''SELECT COALESCE(SUM(reserved_cost),0)
          FROM model_call_reservations WHERE tenant_id=? AND task_id=? AND
          cost_state IN ('KNOWN','KNOWN_ZERO') AND state IN ('ACTIVE','SETTLED')''',
          (self.tenant_id,task_id)).fetchone()[0]
        if tenant_budget is not None and known_tenant+(reserved or 0)>tenant_budget:
            raise ValueError('TENANT_BUDGET_EXHAUSTED')
        if task_budget is not None and known_task+(reserved or 0)>task_budget:
            raise ValueError('TASK_BUDGET_EXHAUSTED')
        if (tenant_budget is not None and self.db.execute('''SELECT 1 FROM
              model_call_reservations WHERE tenant_id=? AND cost_state=? AND
              state='SETTLED' LIMIT 1''',(self.tenant_id,UNKNOWN)).fetchone()):
            raise ValueError('UNKNOWN_COST_BUDGET_HOLD')
        if (task_budget is not None and self.db.execute('''SELECT 1 FROM
              model_call_reservations WHERE tenant_id=? AND task_id=? AND
              cost_state=? AND state='SETTLED' LIMIT 1''',(
              self.tenant_id,task_id,UNKNOWN)).fetchone()):
            raise ValueError('UNKNOWN_COST_BUDGET_HOLD')
        reservation_id=hashlib.sha256(canonical({'tenant':self.tenant_id,
          'request':request_id,'attempt':attempt_number}).encode()).hexdigest()
        self.db.execute('''INSERT INTO model_call_reservations VALUES
          (?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,reservation_id,
          request_id,attempt_number,task_id,provider_id,model_id,input_tokens,
          output_tokens,reserved,cost_state,'ACTIVE',now,None))
        return {'reservation_id':reservation_id,'cost_state':cost_state,
                'reserved_cost':reserved,'provider':provider,'model':model}

    def _settle_reservation_locked(self,reservation_id,state,now,
                                   cost_state=None,cost_value=None):
        if cost_state is None:
            changed=self.db.execute('''UPDATE model_call_reservations SET state=?,
              settled_at=? WHERE tenant_id=? AND reservation_id=? AND
              state='ACTIVE' ''',(state,now,self.tenant_id,reservation_id)).rowcount
        else:
            changed=self.db.execute('''UPDATE model_call_reservations SET state=?,
              settled_at=?,cost_state=?,reserved_cost=? WHERE tenant_id=? AND
              reservation_id=? AND state='ACTIVE' ''',(state,now,cost_state,
              cost_value,self.tenant_id,reservation_id)).rowcount
        if changed!=1:raise ValueError('ACTIVE_RESERVATION_REQUIRED')

    def register_benchmark_suite(self, suite_version, cases):
        principal=self._admin();_text(suite_version,'suite_version')
        if not isinstance(cases,list) or not cases:raise ValueError('BENCHMARK_CASES_REQUIRED')
        normalized=[]
        for case in cases:
            if set(case)!={'case_id','capability','messages','expected_contains'}:
                raise ValueError('EXACT_BENCHMARK_CASE_REQUIRED')
            if not isinstance(case['messages'],list):raise ValueError('BENCHMARK_MESSAGES_REQUIRED')
            normalized.append(case)
        self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            for case in normalized:
                self.db.execute('''INSERT INTO model_benchmark_cases VALUES
                  (?,?,?,?,?,?)''',(self.tenant_id,suite_version,
                  _text(case['case_id'],'case_id'),_text(case['capability'],'capability'),
                  canonical(case['messages']),_text(case['expected_contains'],
                  'expected_contains')))
            self._audit(principal,'BENCHMARK_SUITE_REGISTER',suite_version,
                        {'case_count':len(normalized)},self.clock())
        return {'suite_version':suite_version,'case_count':len(normalized)}

    def run_benchmark(self, provider_id, model_id, suite_version,
                      adapter=None, allow_paid=False, now=None,
                      allow_unverified_free_probe=False):
        """Run the registered TEST_ONLY cases through the real adapter path."""
        self._admin();now=self.clock() if now is None else now
        provider=self.db.execute('''SELECT * FROM model_providers WHERE
          tenant_id=? AND provider_id=? AND enabled=1''',(self.tenant_id,
          provider_id)).fetchone()
        model=self.db.execute('''SELECT * FROM model_catalog WHERE tenant_id=?
          AND provider_id=? AND model_id=? AND enabled=1''',(self.tenant_id,
          provider_id,model_id)).fetchone()
        cases=list(self.db.execute('''SELECT * FROM model_benchmark_cases WHERE
          tenant_id=? AND suite_version=? ORDER BY case_id''',(self.tenant_id,
          suite_version)))
        if provider is None or model is None or not cases:
            raise ValueError('ACTIVE_MODEL_AND_SUITE_REQUIRED')
        if allow_unverified_free_probe:
            effective=(UNKNOWN if UNKNOWN in
              (provider['price_state'],model['price_state']) else
              'KNOWN_PAID' if 'KNOWN_PAID' in
              (provider['price_state'],model['price_state']) else 'KNOWN_FREE')
            if (allow_paid or effective!='KNOWN_FREE' or
                    provider['retry_limit']!=0):
                raise ValueError('ZERO_COST_NO_RETRY_PROBE_REQUIRED')
            if len(cases)!=1:
                raise ValueError('SINGLE_CASE_FREE_PROBE_REQUIRED')
            prior=self.db.execute('''SELECT 1 FROM model_call_attempts WHERE
              tenant_id=? AND provider_id=? AND model_id=? AND worker_id=?
              LIMIT 1''',(self.tenant_id,provider_id,model_id,
              'benchmark:'+suite_version)).fetchone()
            if prior is not None:
                raise ValueError('FREE_PROBE_ALREADY_ATTEMPTED_RECONCILE')
        adapter=adapter or ({'siliconflow':SiliconFlowAdapter(),
          'openai-compatible':OpenAICompatibleAdapter()}[provider['adapter_type']])
        started=time.monotonic();passed=0;input_tokens=0;output_tokens=0;evidence=[]
        input_complete=True;output_complete=True
        secret=self.provider_secret(provider_id)
        benchmark_output_tokens=(128 if allow_unverified_free_probe else 512)
        for index,case in enumerate(cases,1):
            request_id=hashlib.sha256(canonical({'tenant':self.tenant_id,
              'provider':provider_id,'model':model_id,'suite':suite_version,
              'case':case['case_id'],'observed_at':now}).encode()).hexdigest()
            estimated=max(1,len(case['messages_json'].encode())//4)
            try:
                self.db.execute('BEGIN IMMEDIATE')
                reservation=self._reserve_call_locked(provider_id,model_id,
                  request_id,'BENCHMARK:'+suite_version,1,estimated,
                  benchmark_output_tokens,
                  bool(allow_paid),provider['config_version'],now,
                  allow_unverified_free_probe=allow_unverified_free_probe)
                self.db.execute('''INSERT INTO model_call_attempts VALUES
                  (?,?,?,?,?,?,?)''',(self.tenant_id,request_id,1,provider_id,
                  model_id,'benchmark:'+suite_version,now))
                self.db.commit()
            except Exception as exc:
                self.db.rollback()
                evidence.append({'case_id':case['case_id'],'passed':False,
                  'error_kind':str(exc)})
                continue
            try:
                result=adapter.invoke(provider['base_url'],secret,model_id,
                  json.loads(case['messages_json']),provider['timeout_seconds'],
                  benchmark_output_tokens)
                ok=case['expected_contains'] in result['content']
                passed+=int(ok)
                if result['usage'].get('input_tokens') is not None:
                    input_tokens+=result['usage']['input_tokens']
                else:input_complete=False
                if result['usage'].get('output_tokens') is not None:
                    output_tokens+=result['usage']['output_tokens']
                else:output_complete=False
                evidence.append({'case_id':case['case_id'],'passed':ok,
                  'provider_request_id':result['provider_request_id']})
            except ProviderError as exc:
                input_complete=False;output_complete=False
                evidence.append({'case_id':case['case_id'],'passed':False,
                  'error_kind':exc.kind})
                result=None
            self.db.execute('BEGIN IMMEDIATE')
            with self.db:
                usage=(result or {}).get('usage') or {}
                outcome=('SUCCEEDED' if result is not None else UNKNOWN)
                usage_complete=(usage.get('input_tokens') is not None and
                                usage.get('output_tokens') is not None)
                if (result is None or not usage_complete or
                        UNKNOWN in (provider['price_state'],model['price_state'])):
                    actual_state=UNKNOWN;actual_cost=None
                elif 'KNOWN_PAID' in (provider['price_state'],model['price_state']):
                    actual_state='KNOWN';actual_cost=(usage.get('input_tokens',0)*
                      model['input_unit_cost']+usage.get('output_tokens',0)*
                      model['output_unit_cost'])
                else:actual_state='KNOWN_ZERO';actual_cost=0.0
                self._settle_reservation_locked(reservation['reservation_id'],
                                                'SETTLED',now,actual_state,actual_cost)
                self.db.execute('''INSERT INTO model_usage_attempts(tenant_id,request_id,attempt_number,provider_id,model_id,input_tokens,output_tokens,cost_state,cost_value,outcome,observed_at) VALUES
                  (?,?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,request_id,1,
                  provider_id,model_id,usage.get('input_tokens'),
                  usage.get('output_tokens'),actual_state,actual_cost,outcome,now))
        score=float(passed)/len(cases);duration=int((time.monotonic()-started)*1000)
        identity=canonical({'tenant':self.tenant_id,'provider':provider_id,
          'model':model_id,'suite':suite_version,'at':now})
        evaluation_id=hashlib.sha256(identity.encode()).hexdigest()
        state='QUALIFIED' if score==1.0 else 'NOT_QUALIFIED'
        self.db.execute('''INSERT INTO model_evaluations(
          tenant_id,evaluation_id,provider_id,model_id,suite_version,
          quality_score,duration_ms,input_tokens,output_tokens,retries,
          rework_count,state,evidence_json,observed_at,input_usage_state,
          output_usage_state) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',(
          self.tenant_id,evaluation_id,
          provider_id,model_id,suite_version,score,duration,input_tokens,
          output_tokens,0,0,state,canonical(evidence),now,
          'KNOWN' if input_complete else ('PARTIAL' if input_tokens else UNKNOWN),
          'KNOWN' if output_complete else ('PARTIAL' if output_tokens else UNKNOWN)));
        if allow_unverified_free_probe:
            if state=='QUALIFIED':
                quota=('AVAILABLE',
                  'REAL_BENCHMARK_CALL_SUCCEEDED_NOT_BALANCE:'+suite_version,
                  now,None)
                action='FREE_MODEL_CALLABILITY_VERIFIED'
            else:
                kinds=sorted(set(item.get('error_kind','QUALITY_MISMATCH')
                  for item in evidence if not item['passed']))
                quota=(UNKNOWN,'REAL_BENCHMARK_NOT_QUALIFIED:'+suite_version,
                  now,'NO_RETRY_'+('_'.join(kinds) if kinds else
                  'QUALITY_MISMATCH'))
                action='FREE_MODEL_CALLABILITY_NOT_VERIFIED'
            self.db.execute('''INSERT OR REPLACE INTO model_quota_status VALUES
              (?,?,?,?,?,?,?)''',(self.tenant_id,provider_id,quota[0],quota[1],
              quota[2],quota[3],now))
            self._audit(self._principal(),action,model_id,
              {'provider_id':provider_id,'model_id':model_id,
               'suite_version':suite_version,'evaluation_id':evaluation_id,
               'evaluation_state':state,'quota_balance':'NOT_ASSERTED',
               'automatic_retry':False},now)
        self.db.commit()
        return {'evaluation_id':evaluation_id,'state':state,
                'quality_score':score,'duration_ms':duration}

    def assert_host_lifecycle(self, binding, _allow_unsettled_supervision=False):
        # Called only by trusted host wiring, never from model content/tool args.
        task_id=binding['task_id'];attempt_id=binding['attempt_id']
        self.gateway.assert_task_context(self.context,task_id)
        self._assert_expected_project(task_id,binding['project_id'])
        task=self.gateway.supervisor._task(task_id)
        if task['attempt_id']!=attempt_id:raise ValueError('STALE_TASK_ATTEMPT')
        if self._principal()!=binding['principal_id']:
            raise ValueError('AUTHENTICATED_LIFECYCLE_PRINCIPAL_REQUIRED')
        role=self.db.execute('''SELECT r.phase,r.review_kind,r.enabled,
          a.principal_id,a.role_version FROM model_assignments a JOIN role_templates r
          ON r.tenant_id=a.tenant_id AND r.role_id=a.role_id AND r.version=a.role_version
          WHERE a.tenant_id=? AND a.task_id=? AND a.attempt_id=? AND a.role_id=?''',
          (self.tenant_id,task_id,attempt_id,binding['role_id'])).fetchone()
        if (role is None or role['enabled']!=1 or role['phase']!=binding['phase']
                or role['principal_id']!=binding['principal_id']
                or role['role_version']!=binding['role_version']
                or role['review_kind']!=binding.get('review_kind')):
            raise ValueError('CURRENT_HOST_LIFECYCLE_ROLE_REQUIRED')
        if self.db.execute("SELECT 1 FROM events WHERE task_id=? AND kind='DEVELOPMENT_CONTRACT'",(task_id,)).fetchone():
            raise ValueError('CONTROLLED_DEVELOPMENT_REVIEW_REQUIRED')
        resources=json.loads(task['resource_scope_json'])
        if (task['stage'] not in ('TEST_ONLY','TEST_ONLY_EXECUTION') or not resources
                or any(not isinstance(key,str) or not key.startswith('fake:') for key in resources)):
            raise ValueError('CONTROLLED_NON_TEST_COMPLETION_REQUIRED')
        unsettled=self.db.execute('''SELECT 1 FROM model_requests WHERE tenant_id=?
          AND task_id=? AND attempt_id=? AND state NOT IN ('SUCCEEDED','FAILED','CANCELLED')''',
          (self.tenant_id,task_id,attempt_id)).fetchone()
        if _allow_unsettled_supervision:
            # This internal switch is only for a locked, read-only authorization
            # check before writing a HOLD/outbox; it never admits execution.
            if (_allow_unsettled_supervision is not True or not self.db.in_transaction or not unsettled or
                binding.get('phase')!='ACCEPTOR' or not binding.get('candidate_id')):
                raise ValueError('MODEL_SUPERVISION_SCOPE_REQUIRED')
        elif unsettled:
            raise ValueError('MODEL_SIDE_EFFECT_RECONCILIATION_REQUIRED')
        if binding.get('candidate_id'):
            row=self.db.execute('''SELECT task_id,attempt_id FROM delivery_candidates
              WHERE tenant_id=? AND candidate_id=?''',
              (self.tenant_id,binding['candidate_id'])).fetchone()
            if row is None or tuple(row)!=(task_id,attempt_id):
                raise ValueError('EXACT_HOST_CANDIDATE_REQUIRED')
        return task

    @_host_lifecycle_transaction
    def submit_candidate(self, task_id, artifact_sha256, checklist_sha256,
                         submitted_by, now=None):
        now=self.clock() if now is None else now
        self.gateway.assert_task_context(self.context,task_id)
        if submitted_by!=self._principal():
            raise ValueError('AUTHENTICATED_EXECUTOR_REQUIRED')
        _sha(artifact_sha256,'artifact_sha256')
        _sha(checklist_sha256,'checklist_sha256')
        if self.db.in_transaction:
            prior=self.db.execute('SELECT * FROM delivery_candidates WHERE tenant_id=? AND task_id=? AND artifact_sha256=? AND attempt_id=?',
                (self.tenant_id,task_id,artifact_sha256,self.gateway.supervisor._task(task_id)['attempt_id'])).fetchone()
            if prior is not None:
                if prior['submitted_by']!=submitted_by or prior['checklist_sha256']!=checklist_sha256:
                    raise ValueError('CANDIDATE_IDEMPOTENCY_CONFLICT')
                self._require_candidate_snapshot(prior)
                return {'candidate_id':prior['candidate_id'],'state':prior['state'],'duplicate':True}
        task=self.gateway.supervisor._task(task_id)
        if (task['authority_state']!='VALID' or
                task['authority_valid_until'] is None or
                not now<task['authority_valid_until'] or
                task['state'] not in ('STARTED','RUNNING')):
            if not self._recovery_ready(task,artifact_sha256):
                raise ValueError('CURRENT_CANDIDATE_ATTEMPT_REQUIRED')
        in_flight=self.db.execute('''SELECT 1 FROM model_requests WHERE tenant_id=?
          AND task_id=? AND attempt_id=? AND state IN ('RUNNING',?) LIMIT 1''',(
          self.tenant_id,task_id,task['attempt_id'],UNKNOWN)).fetchone()
        if in_flight is not None:raise ValueError('MODEL_SIDE_EFFECT_RECONCILIATION_REQUIRED')
        checklist=self.db.execute('''SELECT * FROM acceptance_checklists WHERE
          tenant_id=? AND task_id=? AND attempt_id=? AND content_sha256=?''',(
          self.tenant_id,task_id,task['attempt_id'],checklist_sha256)).fetchone()
        if checklist is None:raise ValueError('EXECUTED_CHECKLIST_EVIDENCE_REQUIRED')
        if not checklist['all_required_passed'] or checklist['has_unexecuted']:
            raise ValueError('CHECKLIST_INCOMPLETE')
        assignment=self.db.execute('''SELECT r.review_kind FROM model_assignments a JOIN
          role_templates r ON r.tenant_id=a.tenant_id AND r.role_id=a.role_id
          AND r.version=a.role_version WHERE a.tenant_id=? AND a.task_id=? AND
          a.attempt_id=? AND a.principal_id=? AND r.phase='EXECUTOR' ''',
          (self.tenant_id,task_id,task['attempt_id'],submitted_by)).fetchone()
        if assignment is None:raise ValueError('EXECUTOR_ASSIGNMENT_REQUIRED')
        candidate_id=hashlib.sha256(canonical({'tenant':self.tenant_id,
          'task':task_id,'attempt':task['attempt_id'],'artifact':artifact_sha256}).encode()).hexdigest()
        unit=self.db.execute('''SELECT * FROM execution_units WHERE tenant_id=?
          AND task_id=?''',(self.tenant_id,task_id)).fetchone() if self.db.execute(
          "SELECT 1 FROM sqlite_master WHERE name='execution_units'").fetchone() else None
        dispatch=self.db.execute('''SELECT * FROM dispatch_preflights WHERE
          tenant_id=? AND task_id=? ORDER BY observed_at DESC LIMIT 1''',(
          self.tenant_id,task_id)).fetchone() if self.db.execute(
          "SELECT 1 FROM sqlite_master WHERE name='dispatch_preflights'").fetchone() else None
        request_binding=self.db.execute('''SELECT b.* FROM model_request_bindings b
          JOIN model_requests r ON r.tenant_id=b.tenant_id AND r.request_id=b.request_id
          WHERE r.tenant_id=? AND r.task_id=? AND r.attempt_id=? AND
          r.state='SUCCEEDED' ORDER BY r.updated_at DESC LIMIT 1''',(
          self.tenant_id,task_id,task['attempt_id'])).fetchone()
        snapshot={'task_id':task_id,'attempt_id':task['attempt_id'],
          'artifact_sha256':artifact_sha256,'checklist_sha256':checklist_sha256,
          'task_spec_sha256':hashlib.sha256(canonical(dict(self.db.execute(
          '''SELECT goal,deliverables_json,acceptance_json FROM task_work_specs
          WHERE tenant_id=? AND task_id=?''',(self.tenant_id,task_id)).fetchone()
          )).encode()).hexdigest(),'unit':dict(unit) if unit else None,
          'dispatch_preflight_id':dispatch['preflight_id'] if dispatch else None,
          'skill_snapshot_sha256':request_binding['skill_snapshot_sha256']
          if request_binding else None}
        snapshot_json=canonical(snapshot);snapshot_sha=hashlib.sha256(
          snapshot_json.encode()).hexdigest()
        if not self.db.in_transaction:self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            self.db.execute('''INSERT INTO delivery_candidates VALUES
              (?,?,?,?,?,?,?,?,?,?,?,?,?)''',(self.tenant_id,candidate_id,task_id,
              task['attempt_id'],artifact_sha256,checklist_sha256,submitted_by,None,
              None,'SUBMITTED',canonical([]),now,now))
            self.db.execute('''INSERT INTO candidate_snapshots VALUES
              (?,?,?,?,?)''',(self.tenant_id,candidate_id,snapshot_json,
              snapshot_sha,now))
            self._audit(submitted_by,'CANDIDATE_SUBMITTED',candidate_id,
              {'task_id':task_id,'attempt_id':task['attempt_id'],
               'artifact_sha256':artifact_sha256,'snapshot_sha256':snapshot_sha},now)
        return {'candidate_id':candidate_id,'state':'SUBMITTED'}

    def _require_candidate_snapshot(self,row):
        return self.require_snapshot_from_db(self.db,self.tenant_id,row)

    @staticmethod
    def require_snapshot_from_db(db,tenant_id,row):
        snapshot_row=db.execute('''SELECT * FROM candidate_snapshots WHERE
          tenant_id=? AND candidate_id=?''',(tenant_id,
          row['candidate_id'])).fetchone()
        if snapshot_row is None:raise ValueError('CANDIDATE_SNAPSHOT_REQUIRED')
        snapshot=json.loads(snapshot_row['snapshot_json'])
        if (snapshot['task_id']!=row['task_id'] or
                snapshot['attempt_id']!=row['attempt_id'] or
                snapshot['artifact_sha256']!=row['artifact_sha256'] or
                snapshot['checklist_sha256']!=row['checklist_sha256']):
            raise ValueError('CANDIDATE_SNAPSHOT_MISMATCH')
        spec=db.execute('''SELECT goal,deliverables_json,acceptance_json FROM
          task_work_specs WHERE tenant_id=? AND task_id=?''',(tenant_id,
          row['task_id'])).fetchone()
        if spec is None or hashlib.sha256(canonical(dict(spec)).encode()).hexdigest()!= \
                snapshot['task_spec_sha256']:
            raise ValueError('FROZEN_SCOPE_CHANGED')
        if snapshot['unit'] is not None:
            unit=db.execute('''SELECT * FROM execution_units WHERE tenant_id=?
              AND task_id=?''',(tenant_id,row['task_id'])).fetchone()
            if unit is None or canonical(dict(unit))!=canonical(snapshot['unit']):
                raise ValueError('FROZEN_SCOPE_CHANGED')
        if snapshot['dispatch_preflight_id'] is not None:
            dispatch=db.execute('''SELECT preflight_id FROM dispatch_preflights
              WHERE tenant_id=? AND task_id=? ORDER BY observed_at DESC,
              preflight_id DESC LIMIT 1''',(tenant_id,row['task_id'])).fetchone()
            if dispatch is None or dispatch['preflight_id']!=snapshot['dispatch_preflight_id']:
                raise ValueError('FROZEN_PREFLIGHT_CHANGED')
        checklist=db.execute('''SELECT content_sha256,all_required_passed,
          has_unexecuted FROM acceptance_checklists WHERE tenant_id=? AND task_id=?
          AND attempt_id=? AND content_sha256=?''',(tenant_id,row['task_id'],
          row['attempt_id'],snapshot['checklist_sha256'])).fetchone()
        if checklist is None or not checklist['all_required_passed'] or \
                checklist['has_unexecuted']:
            raise ValueError('FROZEN_CHECKLIST_INVALID')
        if snapshot['skill_snapshot_sha256'] is not None:
            assignment=db.execute('''SELECT role_id,role_version FROM
              model_assignments WHERE tenant_id=? AND task_id=? AND attempt_id=?
              AND principal_id=?''',(tenant_id,row['task_id'],
              row['attempt_id'],row['submitted_by'])).fetchone()
            skills=list(db.execute('''SELECT b.skill_id,b.skill_version,
              s.content_sha256,s.state FROM role_skill_bindings b JOIN
              approved_skills s ON s.tenant_id=b.tenant_id AND
              s.skill_id=b.skill_id AND s.skill_version=b.skill_version WHERE
              b.tenant_id=? AND b.role_id=? AND b.role_version=? AND
              b.status='APPROVED' ORDER BY b.skill_id''',(tenant_id,
              assignment['role_id'],assignment['role_version']))) if assignment else []
            current=(hashlib.sha256(canonical([dict(x) for x in skills]).encode()).hexdigest()
                     if skills else None)
            if current!=snapshot['skill_snapshot_sha256'] or any(
                    x['state']!='APPROVED' for x in skills):
                raise ValueError('FROZEN_SKILL_CHANGED')
        return snapshot_row['snapshot_sha256']

    @_host_lifecycle_transaction
    def review_candidate(self, candidate_id, reviewer, findings, passed,
                         review_kind='QA',now=None):
        now=self.clock() if now is None else now
        row=self.db.execute('''SELECT * FROM delivery_candidates WHERE
          tenant_id=? AND candidate_id=?''',(self.tenant_id,candidate_id)).fetchone()
        if row is None:raise KeyError(candidate_id)
        task=self.gateway.supervisor._task(row['task_id'])
        if (task['attempt_id']!=row['attempt_id'] or
                task['authority_state']!='VALID' or
                task['authority_valid_until'] is None or
                not now<task['authority_valid_until'] or
                task['state'] not in ('STARTED','RUNNING')):
            if not self._recovery_ready(task,row['artifact_sha256']):
                raise ValueError('CURRENT_CANDIDATE_ATTEMPT_REQUIRED')
        if self.db.in_transaction:
            prior=self.db.execute('SELECT * FROM candidate_reviews WHERE tenant_id=? AND candidate_id=? AND reviewer=?',
                (self.tenant_id,candidate_id,reviewer)).fetchone()
            if prior is not None:
                prior_pass=prior['decision'] in ('QA_PASSED','SECURITY_PASSED','REVIEW_PASSED')
                if (prior['review_kind']!=review_kind or json.loads(prior['findings_json'])!=findings
                        or prior_pass!=(passed and not findings)):
                    raise ValueError('REVIEW_IDEMPOTENCY_CONFLICT')
                self._require_candidate_snapshot(row)
                return {'candidate_id':candidate_id,'state':row['state'],'finding_count':len(findings),'duplicate':True}
        if row['state'] not in ('SUBMITTED','QA_PASSED','SECURITY_PASSED'):
            raise ValueError('REVIEWABLE_CANDIDATE_REQUIRED')
        if review_kind not in ('QA','SECURITY'):
            raise ValueError('REVIEW_KIND_REQUIRED')
        self._require_candidate_snapshot(row)
        if reviewer!=self._principal():
            raise ValueError('AUTHENTICATED_REVIEWER_REQUIRED')
        if reviewer==row['submitted_by']:raise ValueError('SELF_REVIEW_FORBIDDEN')
        if self.db.execute('''SELECT 1 FROM candidate_reviews WHERE tenant_id=?
          AND candidate_id=? AND reviewer=?''',(self.tenant_id,candidate_id,
          reviewer)).fetchone() is not None:
            raise ValueError('INDEPENDENT_REVIEW_IDENTITIES_REQUIRED')
        assignment=self.db.execute('''SELECT r.review_kind FROM model_assignments a JOIN
          role_templates r ON r.tenant_id=a.tenant_id AND r.role_id=a.role_id
          AND r.version=a.role_version WHERE a.tenant_id=? AND a.task_id=? AND
          a.attempt_id=? AND a.principal_id=? AND r.phase='REVIEWER' ''',
          (self.tenant_id,row['task_id'],row['attempt_id'],reviewer)).fetchone()
        if assignment is None:raise ValueError('INDEPENDENT_REVIEW_ASSIGNMENT_REQUIRED')
        if assignment['review_kind']!=review_kind:
            raise ValueError('REVIEWER_MANDATE_MISMATCH')
        if not isinstance(findings,list):raise ValueError('FINDINGS_ARRAY_REQUIRED')
        if self.db.execute('''SELECT 1 FROM candidate_reviews WHERE tenant_id=?
          AND candidate_id=? AND review_kind=?''',(self.tenant_id,candidate_id,
          review_kind)).fetchone() is not None:
            raise ValueError('REVIEW_KIND_ALREADY_RECORDED')
        if not passed or findings:state='CHANGES_REQUESTED'
        else:
            other='SECURITY' if review_kind=='QA' else 'QA'
            other_pass=self.db.execute('''SELECT 1 FROM candidate_reviews WHERE
              tenant_id=? AND candidate_id=? AND review_kind=? AND
              decision IN ('QA_PASSED','SECURITY_PASSED')''',(self.tenant_id,
              candidate_id,other)).fetchone()
            state='REVIEW_PASSED' if other_pass else review_kind+'_PASSED'
        review_body=canonical({'candidate_id':candidate_id,'reviewer':reviewer,
          'review_kind':review_kind,'decision':state,'findings':findings,
          'observed_at':now})
        review_id=hashlib.sha256(review_body.encode()).hexdigest()
        if not self.db.in_transaction:self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            changed=self.db.execute('''UPDATE delivery_candidates SET
              reviewed_by=?,state=?,findings_json=?,updated_at=? WHERE
              tenant_id=? AND candidate_id=? AND state IN
              ('SUBMITTED','QA_PASSED','SECURITY_PASSED')''',
              (reviewer,state,canonical(findings),now,self.tenant_id,
               candidate_id)).rowcount
            if changed!=1:raise ValueError('REVIEWABLE_CANDIDATE_REQUIRED')
            self.db.execute('''INSERT INTO candidate_reviews(
              tenant_id,candidate_id,review_id,reviewer,review_kind,decision,
              findings_json,observed_at) VALUES (?,?,?,?,?,?,?,?)''',(
              self.tenant_id,candidate_id,review_id,reviewer,review_kind,
              state,canonical(findings),now))
            self._audit(reviewer,'CANDIDATE_REVIEWED',candidate_id,
              {'review_kind':review_kind,'decision':state,
               'finding_count':len(findings)},now)
        return {'candidate_id':candidate_id,'state':state,
                'finding_count':len(findings)}

    def _require_candidate_review_receipts(self,row):
        """Recheck both original independently assigned review records."""
        reviews=self.db.execute('''SELECT * FROM candidate_reviews WHERE tenant_id=? AND candidate_id=?''',
          (self.tenant_id,row['candidate_id'])).fetchall()
        if len(reviews)!=2 or {x['review_kind'] for x in reviews}!={'QA','SECURITY'}:
            raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
        if len({x['reviewer'] for x in reviews})!=2 or any(x['reviewer']==row['submitted_by'] for x in reviews):
            raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
        for review in reviews:
            try:findings=json.loads(review['findings_json'])
            except (TypeError,ValueError):raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
            if findings!=[] or review['decision'] not in (review['review_kind']+'_PASSED','REVIEW_PASSED'):
                raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
            body=canonical({'candidate_id':row['candidate_id'],'reviewer':review['reviewer'],
              'review_kind':review['review_kind'],'decision':review['decision'],'findings':findings,
              'observed_at':review['observed_at']})
            if hashlib.sha256(body.encode()).hexdigest()!=review['review_id']:
                raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
            assigned=self.db.execute('''SELECT a.state,r.enabled,r.phase,r.review_kind FROM model_assignments a
              JOIN role_templates r ON r.tenant_id=a.tenant_id AND r.role_id=a.role_id AND r.version=a.role_version
              WHERE a.tenant_id=? AND a.task_id=? AND a.attempt_id=? AND a.principal_id=?
                AND r.phase='REVIEWER' AND r.review_kind=?''',
              (self.tenant_id,row['task_id'],row['attempt_id'],review['reviewer'],review['review_kind'])).fetchall()
            if len(assigned)!=1 or tuple(assigned[0])!=('ASSIGNED',1,'REVIEWER',review['review_kind']):
                raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
            audits=self.db.execute('''SELECT detail_json FROM model_audit WHERE tenant_id=? AND principal_id=?
              AND action='CANDIDATE_REVIEWED' AND target_id=?''',
              (self.tenant_id,review['reviewer'],row['candidate_id'])).fetchall()
            try:
                if len(audits)!=1 or json.loads(audits[0]['detail_json'])!={'review_kind':review['review_kind'],
                  'decision':review['decision'],'finding_count':0}:
                    raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')
            except (TypeError,ValueError):raise ValueError('INDEPENDENT_REVIEW_RECEIPTS_REQUIRED')

    def validate_accept_candidate(self, candidate_id, acceptor, _terminal_recovery=False):
        now=self.clock()
        row=self.db.execute('''SELECT rowid AS candidate_seq,* FROM delivery_candidates WHERE tenant_id=?
          AND candidate_id=?''',(self.tenant_id,candidate_id)).fetchone()
        if row is None:raise KeyError(candidate_id)
        self._require_candidate_snapshot(row)
        task=self.gateway.supervisor._task(row['task_id'])
        current=((task['attempt_id']==row['attempt_id'] and
                  task['authority_state']=='VALID' and
                  task['authority_valid_until'] is not None and
                  now<task['authority_valid_until'] and
                  (task['state'] in ('STARTED','RUNNING') or
                   (_terminal_recovery is True and task['state']=='SUCCESS'))) or
                 (task['attempt_id']==row['attempt_id'] and task['state']=='SUCCESS' and
                  (task['authority_state']=='REVOKED' or
                   (_terminal_recovery is True and task['authority_state']=='REVOKING'))))
        if not current and not self._recovery_ready(task,row['artifact_sha256']):
            raise ValueError('CURRENT_CANDIDATE_ATTEMPT_REQUIRED')
        if task['state']=='SUCCESS':
            self._require_terminal_artifact(row)
        if acceptor!=self._principal():
            raise ValueError('AUTHENTICATED_ACCEPTOR_REQUIRED')
        if row['state']!='REVIEW_PASSED':raise ValueError('REVIEW_PASS_REQUIRED')
        self._require_candidate_review_receipts(row)
        newer=self.db.execute('''SELECT 1 FROM delivery_candidates WHERE
          tenant_id=? AND task_id=? AND attempt_id=? AND rowid>?
          LIMIT 1''',(self.tenant_id,row['task_id'],row['attempt_id'],
          row['candidate_seq'])).fetchone()
        if newer is not None:raise ValueError('LATEST_CANDIDATE_REQUIRED')
        if (acceptor==row['submitted_by'] or self.db.execute('''SELECT 1 FROM
              candidate_reviews WHERE tenant_id=? AND candidate_id=? AND
              reviewer=?''',(self.tenant_id,candidate_id,acceptor)).fetchone()):
            raise ValueError('INDEPENDENT_ACCEPTANCE_REQUIRED')
        assignment=self.db.execute('''SELECT 1 FROM model_assignments a JOIN
          role_templates r ON r.tenant_id=a.tenant_id AND r.role_id=a.role_id
          AND r.version=a.role_version WHERE a.tenant_id=? AND a.task_id=? AND
          a.attempt_id=? AND a.principal_id=? AND r.phase='ACCEPTOR' ''',
          (self.tenant_id,row['task_id'],row['attempt_id'],acceptor)).fetchone()
        if assignment is None:raise ValueError('ACCEPTOR_ASSIGNMENT_REQUIRED')
        return dict(row)

    @_host_lifecycle_transaction
    def accept_candidate(self, candidate_id, acceptor, now=None):
        host_atomic=self.db.in_transaction
        now=self.clock() if now is None else now
        row=self.db.execute('''SELECT * FROM delivery_candidates WHERE tenant_id=?
          AND candidate_id=?''',(self.tenant_id,candidate_id)).fetchone()
        if row is None:raise KeyError(candidate_id)
        task=self.gateway.supervisor._task(row['task_id'])
        if (task['attempt_id']!=row['attempt_id'] or task['state']!='SUCCESS'
                or task['authority_state']!='REVOKED'):
            raise ValueError('CANONICAL_TASK_SUCCESS_REQUIRED')
        if host_atomic:
            self._require_candidate_snapshot(row)
            self.require_host_resource_release(row)
        self._require_terminal_artifact(row)
        if acceptor!=self._principal():
            raise ValueError('AUTHENTICATED_ACCEPTOR_REQUIRED')
        if row['state']!='REVIEW_PASSED':raise ValueError('REVIEW_PASS_REQUIRED')
        self._require_candidate_review_receipts(row)
        newer=self.db.execute('''SELECT 1 FROM delivery_candidates WHERE
          tenant_id=? AND task_id=? AND attempt_id=? AND rowid>(SELECT rowid
          FROM delivery_candidates WHERE tenant_id=? AND candidate_id=?) LIMIT 1''',(
          self.tenant_id,row['task_id'],row['attempt_id'],self.tenant_id,
          candidate_id)).fetchone()
        if newer is not None:raise ValueError('LATEST_CANDIDATE_REQUIRED')
        if (acceptor==row['submitted_by'] or self.db.execute('''SELECT 1 FROM
              candidate_reviews WHERE tenant_id=? AND candidate_id=? AND
              reviewer=?''',(self.tenant_id,candidate_id,acceptor)).fetchone()):
            raise ValueError('INDEPENDENT_ACCEPTANCE_REQUIRED')
        assignment=self.db.execute('''SELECT 1 FROM model_assignments a JOIN
          role_templates r ON r.tenant_id=a.tenant_id AND r.role_id=a.role_id
          AND r.version=a.role_version WHERE a.tenant_id=? AND a.task_id=? AND
          a.attempt_id=? AND a.principal_id=? AND r.phase='ACCEPTOR' ''',
          (self.tenant_id,row['task_id'],row['attempt_id'],acceptor)).fetchone()
        if assignment is None:raise ValueError('ACCEPTOR_ASSIGNMENT_REQUIRED')
        changed=self.db.execute('''UPDATE delivery_candidates SET accepted_by=?,
          state='ACCEPTED',updated_at=? WHERE tenant_id=? AND candidate_id=?
          AND state='REVIEW_PASSED' ''',(acceptor,now,self.tenant_id,
          candidate_id)).rowcount
        if not host_atomic:self.db.commit()
        if changed!=1:raise ValueError('REVIEW_PASS_REQUIRED')
        self._audit(acceptor,'CANDIDATE_ACCEPTED',candidate_id,
          {'task_id':row['task_id'],'attempt_id':row['attempt_id']},now)
        if not host_atomic:self.db.commit()
        return {'candidate_id':candidate_id,'state':'ACCEPTED'}

    def _recovery_ready(self,task,artifact_sha256):
        if task['authority_state']!='REVOKED':return False
        from task_center_mcp_result_recovery import recovery_ready
        return recovery_ready(self,task,artifact_sha256)

    def require_host_resource_release(self, candidate):
        task=self.gateway.supervisor._task(candidate['task_id'])
        release=self.db.execute('SELECT * FROM gateway_resource_releases WHERE task_id=? AND attempt_id=?',
            (candidate['task_id'],candidate['attempt_id'])).fetchone()
        checkpoint=self.db.execute('SELECT * FROM gateway_checkpoints WHERE task_id=? AND attempt_id=? AND checkpoint_id=?',
            (candidate['task_id'],candidate['attempt_id'],release['checkpoint_id'])).fetchone() if release else None
        if (release is None or checkpoint is None or task['authority_state']!='REVOKED'
                or task['attempt_id']!=candidate['attempt_id'] or task['coverage_digest'] in ('',UNKNOWN)
                or release['coverage_digest']!=task['coverage_digest']
                or not release['evidence_ref'].strip() or release['evidence_ref']==UNKNOWN
                or checkpoint['effects_state']!='RECONCILED' or json.loads(checkpoint['inflight_json'])
                or sorted(json.loads(checkpoint['resources_json']))!=sorted(json.loads(task['resource_scope_json']))
                or self.db.execute('SELECT 1 FROM resource_claims WHERE task_id=?',(candidate['task_id'],)).fetchone()
                or self.gateway.supervisor.unresolved_operations(candidate['task_id'])):
            raise ValueError('HOLD_RESOURCE_RELEASE_RECONCILIATION')
        return release

    def _require_terminal_artifact(self, candidate):
        rows=self.db.execute('''SELECT payload_json FROM outbox WHERE task_id=?
          AND attempt_id=?''',(candidate['task_id'],candidate['attempt_id']))
        for row in rows:
            try:payload=json.loads(row['payload_json'])
            except Exception:continue
            if (payload.get('state')=='SUCCESS' and
                    payload.get('artifact_sha256')==candidate['artifact_sha256']):
                return
        raise ValueError('CANONICAL_ARTIFACT_MISMATCH')

    def set_module(self,module_id,version,enabled,now=None):
        self._admin();now=self.clock() if now is None else now
        self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            self.db.execute('''INSERT OR REPLACE INTO module_settings VALUES
              (?,?,?,?,?)''',(self.tenant_id,_text(module_id,'module_id'),
              int(bool(enabled)),_text(version,'version'),now))
            if not enabled and module_id=='xuanjun.scheduler.kernel':
                self.db.execute('''UPDATE model_requests SET state='CANCELLED',
                  error_kind='MODULE_DISABLED',updated_at=? WHERE tenant_id=?
                  AND state IN ('QUEUED','RETRY_WAIT')''',(now,self.tenant_id))
                self.db.execute('''UPDATE role_instances SET desired_state='STOPPED',
                  state=CASE WHEN current_request_id IS NULL THEN 'STOPPED'
                  ELSE 'DRAINING' END,updated_at=? WHERE tenant_id=?''',(
                  now,self.tenant_id))
        return {'module_id':module_id,'version':version,'enabled':bool(enabled)}

    def record_task_spec(self,task_id,goal,deliverables,acceptance,now=None):
        self._admin();now=self.clock() if now is None else now
        self.gateway.assert_task_context(self.context,task_id)
        if not isinstance(deliverables,list) or not isinstance(acceptance,list):
            raise ValueError('TASK_SPEC_ARRAYS_REQUIRED')
        self.db.execute('''INSERT INTO task_work_specs VALUES (?,?,?,?,?,?)''',
          (self.tenant_id,task_id,_text(goal,'goal'),canonical(deliverables),
          canonical(acceptance),now));self.db.commit()
        return {'task_id':task_id,'spec_recorded':True}

    def finance_usage_readback(self, task_id):
        """Read accounting metadata only; never infer a customer contract price.

        Attempt rows are the resource ledger, not additive to request summaries.
        Cache is included in input, reasoning in output; no double addition.
        This method does not route responses to any assistant or session.
        """
        from task_finance_reader import readback
        return readback(self,task_id)

    def consume_finance_rule(self,task_id):
        """Host adapter only, not an HTTP action or a grant/price editing API."""
        from task_finance_metering import capture_rule
        self.db.execute('BEGIN IMMEDIATE')
        try:
            result=capture_rule(self,task_id)
            self.db.commit();return result
        except Exception:
            self.db.rollback();raise

    def finance_budget_snapshot(self,task_id):
        from task_finance_lifecycle import capture_budget
        self.db.execute('BEGIN IMMEDIATE')
        try:
            value=capture_budget(self,task_id);self.db.commit();return value
        except Exception:self.db.rollback();raise

    def finance_bill_draft(self,task_id):
        from task_finance_lifecycle import draft_bill
        self.db.execute('BEGIN IMMEDIATE')
        try:
            value=draft_bill(self,task_id);self.db.commit();return value
        except Exception:self.db.rollback();raise

    def observe_finance_usage(self,request_id,attempt_number,source):
        """Trusted metadata adapter entry, no business text accepted."""
        from task_finance_metering import observe
        self.db.execute('BEGIN IMMEDIATE')
        try:
            result=observe(self,request_id,attempt_number,source)
            self.db.commit();return result
        except Exception:
            self.db.rollback();raise

    def projection(self):
        has_connections=self.db.execute('''SELECT 1 FROM sqlite_master WHERE
          type='table' AND name='service_connections' ''').fetchone() is not None
        return {'providers':self.list_providers(),
          'openai_channel_preference':project_openai_channel_preference(
            self.db,self.tenant_id,getattr(self,'clock',time.time)()),
          'quota_status':[dict(x) for x in self.db.execute('''SELECT
          provider_id,quota_state,quota_source,verified_at,unavailable_reason,
          updated_at FROM model_quota_status WHERE tenant_id=? ORDER BY
          provider_id''',(self.tenant_id,))],
          'connections':([dict(x) for x in self.db.execute('''SELECT
          connection_id,provider_id,purpose,auth_type,destination_origin,issuer,
          scopes_json,supports_refresh,status,config_version,secret_mask,
          access_expires_at,updated_at FROM service_connections WHERE tenant_id=?
          ORDER BY connection_id''',(self.tenant_id,))] if has_connections else []),
          'models':[dict(x) for x in self.db.execute('''SELECT provider_id,
          model_id,capabilities_json,enabled,price_state,input_unit_cost,
          output_unit_cost FROM model_catalog WHERE tenant_id=? ORDER BY
          provider_id,model_id''',(self.tenant_id,))],
          'roles':[dict(x) for x in self.db.execute('''SELECT role_id,version,
          phase,capabilities_json,writer_allowed,enabled,review_kind FROM role_templates
          WHERE tenant_id=? ORDER BY role_id,version''',(self.tenant_id,))],
          'instances':[dict(x) for x in self.db.execute('''SELECT instance_id,
          role_id,role_version,state,desired_state,current_request_id,
          last_checkpoint_json,updated_at FROM role_instances WHERE tenant_id=?
          ORDER BY instance_id''',(self.tenant_id,))],
          'requests':[dict(x) for x in self.db.execute('''SELECT request_id,
          task_id,attempt_id,role_id,provider_id,model_id,state,attempts,
          error_kind,payload_sha256,result_json,lease_owner,lease_until,
          last_heartbeat,checkpoint_json,cancel_requested,created_at,updated_at
          FROM model_requests WHERE tenant_id=?
          ORDER BY created_at,request_id''',(self.tenant_id,))],
          'request_reconciliations':[dict(x) for x in self.db.execute('''SELECT
          request_id,attempt_number,outcome,evidence_ref,result_sha256,
          observed_at FROM model_request_reconciliations WHERE tenant_id=?
          ORDER BY observed_at,request_id,attempt_number''',(self.tenant_id,))],
          'assignments':[dict(x) for x in self.db.execute('''SELECT task_id,
          attempt_id,role_id,role_version,principal_id,provider_id,model_id,
          state,reason,created_at FROM model_assignments WHERE tenant_id=?
          ORDER BY task_id,role_id''',(self.tenant_id,))],
          'usage':[dict(x) for x in self.db.execute('''SELECT provider_id,
          model_id,COUNT(*) AS request_count,SUM(input_tokens) AS input_tokens,
          SUM(output_tokens) AS output_tokens,cost_state,SUM(cost_value) AS
          known_cost FROM model_usage_events WHERE tenant_id=? GROUP BY
          provider_id,model_id,cost_state ORDER BY provider_id,model_id''',
          (self.tenant_id,))],
          'usage_attempts':[dict(x) for x in self.db.execute('''SELECT
          request_id,attempt_number,provider_id,model_id,input_tokens,
          output_tokens,cost_state,cost_value,outcome,observed_at FROM
          model_usage_attempts WHERE tenant_id=? ORDER BY observed_at,
          request_id,attempt_number''',(self.tenant_id,))],
          'evaluations':[dict(x) for x in self.db.execute('''SELECT
          evaluation_id,provider_id,model_id,suite_version,quality_score,
          duration_ms,input_tokens,output_tokens,retries,rework_count,state,
          input_usage_state,output_usage_state,observed_at FROM
          model_evaluations WHERE tenant_id=? ORDER BY
          observed_at,evaluation_id''',(self.tenant_id,))],
          'candidates':[dict(x) for x in self.db.execute('''SELECT candidate_id,
          task_id,attempt_id,artifact_sha256,checklist_sha256,submitted_by,
          reviewed_by,accepted_by,state,findings_json,created_at,updated_at FROM
          delivery_candidates WHERE tenant_id=? ORDER BY created_at,candidate_id''',
          (self.tenant_id,))],
          'candidate_reviews':[dict(x) for x in self.db.execute('''SELECT
          candidate_id,review_id,reviewer,review_kind,decision,findings_json,observed_at
          FROM candidate_reviews WHERE tenant_id=? ORDER BY observed_at,
          review_id''',(self.tenant_id,))],
          'modules':[dict(x) for x in self.db.execute('''SELECT module_id,
          enabled,version,updated_at FROM module_settings WHERE tenant_id=?
          ORDER BY module_id''',(self.tenant_id,))],
          'task_specs':[dict(x) for x in self.db.execute('''SELECT task_id,
          goal,deliverables_json,acceptance_json,created_at FROM task_work_specs
          WHERE tenant_id=? ORDER BY task_id''',(self.tenant_id,))],
          'audit':[dict(x) for x in self.db.execute('''SELECT audit_id,
          principal_id,action,target_id,detail_json,observed_at FROM model_audit
          WHERE tenant_id=? ORDER BY observed_at,audit_id''',(self.tenant_id,))],
          'production_status':'NOT_IMPLEMENTED','mode':'TEST_ONLY'}


class ModelScheduler(object):
    def __init__(self, control, adapters=None, clock=None, worker_id='worker-local', admission=None):
        self.control=control;self.db=control.db;self.clock=clock or time.time
        self.worker_id=_text(worker_id,'worker_id')
        self.admission=admission
        if admission is not None:admission.control=control
        self.adapters=adapters or {'siliconflow':SiliconFlowAdapter(),
          'openai-compatible':OpenAICompatibleAdapter()}

    def _emit_mcp_hold_locked(self,candidate,reason,now):
        """New identity only after a request has entered a new HOLD cycle."""
        prefix='mcp-worker-hold-'+candidate['request_id']
        count=self.db.execute('''SELECT count(*) FROM events WHERE task_id=? AND attempt_id=?
          AND (event_id=? OR event_id GLOB ?) AND kind='SUPERVISION_ACTION'
          AND evidence_ref='MCP_WORKER_ADMISSION_HOLD' ''',
          (candidate['task_id'],candidate['attempt_id'],prefix,prefix+'-*')).fetchone()[0]
        event_id=prefix+'-'+str(count+1)
        payload={'state':'HOLD','action':'RECONCILE_BEFORE_CONTROLLED_REASSIGN',
          'request_id':candidate['request_id'],'reason':reason,
          'requires_effect_reconciliation':True,'takeover_allowed':False}
        self.db.execute('''INSERT INTO events VALUES (?,?,?,?,?,?,?,?)''',
          (candidate['task_id'],candidate['attempt_id'],event_id,'SUPERVISION_ACTION',
           now,'PHASE_EXECUTION','MCP_WORKER_ADMISSION_HOLD',canonical(payload)))
        self.control.gateway.supervisor._enqueue(candidate['task_id'],candidate['attempt_id'],event_id,payload,now)

    def _hold_mcp_request(self,candidate,reason,now):
        """Atomic original queue hold and supervised, not-delivered alert."""
        safe=(reason if isinstance(reason,str) and len(reason)<=80 and
              all(c.isupper() or c.isdigit() or c=='_' for c in reason)
              else 'MCP_WORKER_ADMISSION_REJECTED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            changed=self.db.execute('''UPDATE model_requests SET state='HOLD',error_kind=?,updated_at=?
              WHERE tenant_id=? AND request_id=? AND state IN ('QUEUED','RETRY_WAIT')''',
              (safe,now,candidate['tenant_id'],candidate['request_id'])).rowcount
            if changed:self._emit_mcp_hold_locked(candidate,safe,now)
            self.db.commit()
        except Exception:self.db.rollback();raise

    def resume_mcp_no_call_hold(self,request_id,now=None):
        """Explicit admin recovery only when original ledger proves zero calls."""
        principal=self.control._admin()
        now=self.clock() if now is None else now
        if self.admission is None:raise ValueError('MCP_WORKER_TRUSTED_PLAN_REQUIRED')
        self.db.execute('BEGIN IMMEDIATE')
        try:
            row=self.db.execute('''SELECT r.*,b.connection_id,b.connection_config_version,
                b.writer_fence,b.writer_epoch,b.writer_principal,b.writer_valid_until
              FROM model_requests r JOIN model_request_bindings b ON b.tenant_id=r.tenant_id
              AND b.request_id=r.request_id WHERE r.tenant_id=? AND r.request_id=?''',
              (self.control.tenant_id,request_id)).fetchone()
            if row is None or row['state']!='HOLD' or row['attempts']!=0:
                raise ValueError('MCP_NO_CALL_HOLD_REQUIRED')
            if (self.db.execute('SELECT 1 FROM model_call_attempts WHERE tenant_id=? AND request_id=?',
                  (self.control.tenant_id,request_id)).fetchone() or
                self.db.execute('SELECT 1 FROM model_call_reservations WHERE tenant_id=? AND request_id=?',
                  (self.control.tenant_id,request_id)).fetchone() or
                not self.db.execute("SELECT 1 FROM events WHERE task_id=? AND attempt_id=? AND (event_id=? OR event_id GLOB ?) AND kind='SUPERVISION_ACTION' AND evidence_ref='MCP_WORKER_ADMISSION_HOLD'",(row['task_id'],row['attempt_id'],'mcp-worker-hold-'+request_id,'mcp-worker-hold-'+request_id+'-*')).fetchone()):
                raise ValueError('MCP_NO_CALL_EVIDENCE_REQUIRED')
            self.admission.check(self.db,row,now)
            changed=self.db.execute("UPDATE model_requests SET state='QUEUED',error_kind=NULL,next_attempt_at=?,updated_at=? WHERE tenant_id=? AND request_id=? AND state='HOLD' AND attempts=0",(now,now,self.control.tenant_id,request_id)).rowcount
            if changed!=1:raise ValueError('MCP_HOLD_CHANGED')
            self.control._audit(principal,'MCP_WORKER_NO_CALL_REAUTHORIZED',request_id,{'task_id':row['task_id'],'attempt_id':row['attempt_id']},now)
            self.db.commit()
            return {'request_id':request_id,'state':'QUEUED','provider_called':False}
        except Exception:self.db.rollback();raise

    def run_once(self, now=None):
        now=self.clock() if now is None else now
        # A dead process may have made an external request.  Expiry therefore
        # converges to UNKNOWN for reconciliation, never to an automatic retry.
        self.db.execute('BEGIN IMMEDIATE')
        try:
            lost=[x['request_id'] for x in self.db.execute('''SELECT request_id
              FROM model_requests WHERE tenant_id=? AND state='RUNNING' AND
              lease_until IS NOT NULL AND lease_until<?''',(
              self.control.tenant_id,now))]
            for request_id in lost:
                self.db.execute('''UPDATE model_call_reservations SET
                  state='SETTLED',cost_state=?,reserved_cost=NULL,settled_at=?
                  WHERE tenant_id=? AND request_id=? AND state='ACTIVE' ''',(
                  UNKNOWN,now,self.control.tenant_id,request_id))
            self.db.execute('''UPDATE model_requests SET state=?,error_kind=?,
              lease_owner=NULL,lease_until=NULL,updated_at=? WHERE tenant_id=? AND
              state='RUNNING' AND lease_until IS NOT NULL AND lease_until<?''',
              (UNKNOWN,'WORKER_LOST_SIDE_EFFECT_UNKNOWN',now,
               self.control.tenant_id,now))
            self.db.commit()
        except Exception:self.db.rollback();raise
        # The legacy eligible query has inner joins. Inspect only already-bound
        # MCP queued requests whose required joins disappeared; preserve the
        # old selection semantics for all other scheduler users.
        missing=[]
        if self.db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='mcp_task_bindings'").fetchone():
            missing=list(self.db.execute('''SELECT r.tenant_id,r.request_id,r.task_id,r.attempt_id
              FROM model_requests r JOIN tasks t ON t.task_id=r.task_id
              LEFT JOIN gateway_task_metadata g ON g.task_id=r.task_id AND g.tenant_id=r.tenant_id
              LEFT JOIN model_request_bindings b ON b.tenant_id=r.tenant_id AND b.request_id=r.request_id
              LEFT JOIN model_providers p ON p.tenant_id=r.tenant_id AND p.provider_id=r.provider_id
              LEFT JOIN model_catalog m ON m.tenant_id=r.tenant_id AND m.provider_id=r.provider_id AND m.model_id=r.model_id
              LEFT JOIN model_assignments a ON a.tenant_id=r.tenant_id AND a.task_id=r.task_id AND a.attempt_id=r.attempt_id AND a.role_id=r.role_id
              LEFT JOIN role_templates rt ON rt.tenant_id=a.tenant_id AND rt.role_id=a.role_id AND rt.version=a.role_version
              WHERE r.tenant_id=? AND r.state IN ('QUEUED','RETRY_WAIT') AND r.next_attempt_at<=?
                AND (EXISTS(SELECT 1 FROM mcp_task_bindings mb WHERE mb.tenant_id=r.tenant_id AND mb.request_id=r.request_id AND mb.task_id=r.task_id)
                  OR EXISTS(SELECT 1 FROM model_audit au WHERE au.tenant_id=r.tenant_id AND au.target_id=r.request_id AND au.action='MCP_REGISTERED_QUEUE')
                  OR b.source_metadata_json LIKE '%"MCP_REGISTERED_V1"%'
                  OR (b.source_metadata_json IS NULL AND b.connection_id IS NOT NULL))
                AND (g.task_id IS NULL OR b.request_id IS NULL OR p.provider_id IS NULL OR m.model_id IS NULL OR a.role_id IS NULL OR rt.role_id IS NULL)
              ORDER BY r.created_at,r.request_id LIMIT 64''',(self.control.tenant_id,now)))
            for incomplete in missing:self._hold_mcp_request(incomplete,'MCP_WORKER_CONTEXT_MISSING',now)
        candidates=list(self.db.execute('''WITH eligible AS (SELECT r.*,
          ROW_NUMBER() OVER (PARTITION BY r.provider_id ORDER BY
          CASE WHEN r.state IN ('RUNNING','UNKNOWN') THEN r.next_attempt_at
          ELSE r.created_at END,r.created_at,r.request_id) AS provider_rank FROM model_requests r WHERE
          r.tenant_id=? AND (r.state IN ('QUEUED','RETRY_WAIT') OR
          (r.state IN ('RUNNING','UNKNOWN') AND EXISTS (SELECT 1 FROM
          model_gateway_dispatch gd WHERE gd.tenant_id=r.tenant_id AND gd.request_id=r.request_id))) AND
          r.next_attempt_at<=?) SELECT r.*,b.provider_config_version,
          b.connection_id,b.connection_config_version,b.credential_fingerprint,
          b.credential_generation,b.expected_input_tokens,
          b.max_output_tokens,b.allow_paid,b.writer_fence,b.writer_epoch,
          b.writer_principal,b.writer_valid_until,b.skill_snapshot_sha256,b.work_spec_sha256,
          b.module_version,b.source_metadata_json,b.source_metadata_mac,p.adapter_type,p.base_url,p.timeout_seconds,
          p.retry_limit,p.config_version,p.price_state AS provider_price,
          m.price_state AS model_price,m.input_unit_cost,m.output_unit_cost,m.currency,m.price_version,
          a.principal_id AS instance_id,rt.phase AS role_phase,
          rt.writer_allowed AS role_writer_allowed
          FROM eligible r JOIN
          model_request_bindings b ON b.tenant_id=r.tenant_id AND
          b.request_id=r.request_id JOIN model_providers p ON
          r.tenant_id=p.tenant_id AND r.provider_id=p.provider_id JOIN
          model_catalog m ON m.tenant_id=r.tenant_id AND
          m.provider_id=r.provider_id AND m.model_id=r.model_id JOIN
          model_assignments a ON a.tenant_id=r.tenant_id AND a.task_id=r.task_id
          AND a.attempt_id=r.attempt_id AND a.role_id=r.role_id JOIN
          role_templates rt ON rt.tenant_id=a.tenant_id AND rt.role_id=a.role_id
          AND rt.version=a.role_version
          ORDER BY r.provider_rank,CASE WHEN r.state IN ('RUNNING','UNKNOWN')
          THEN r.next_attempt_at ELSE r.created_at END,r.created_at,r.request_id''',
          (self.control.tenant_id,now)))
        if not candidates:return {'state':'HOLD','reason':'MCP_WORKER_CONTEXT_MISSING'} if missing else {'state':'IDLE'}
        row=None;reservation=None;reserved_secret=None;last_limit=None
        reconciliation=None
        for candidate in candidates:
            controlled=self.db.execute('SELECT 1 FROM model_gateway_dispatch WHERE tenant_id=? AND request_id=?',
                (candidate['tenant_id'],candidate['request_id'])).fetchone() is not None
            # Query original effects even after authority/config changes; never execute.
            if controlled and candidate['state'] in ('RUNNING','UNKNOWN'):
                # At most one read-only reconciliation per tick; keep scanning
                # so pending effects cannot monopolize native or direct dispatch.
                if reconciliation is None:
                    reconciliation=run_controlled(self,candidate,now)
                    with self.db:
                        self.db.execute('''UPDATE model_requests SET next_attempt_at=?
                          WHERE tenant_id=? AND request_id=? AND attempts=?
                          AND state IN ('RUNNING','UNKNOWN')''',(now,
                          candidate['tenant_id'],candidate['request_id'],candidate['attempts']))
                continue
            mcp_table=self.db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='mcp_task_bindings'").fetchone()
            source_bad=False;source_kind=None
            if candidate['source_metadata_json'] is not None or candidate['source_metadata_mac'] is not None:
                try:
                    source=json.loads(candidate['source_metadata_json'])
                    source_kind=source['kind']
                    source_bad=(source_kind not in ('MODEL_DIRECT_V1','MCP_REGISTERED_V1') or
                      hashlib.sha256(candidate['payload_json'].encode('utf-8')).hexdigest()!=candidate['payload_sha256'] or
                      not isinstance(candidate['source_metadata_mac'],str) or not hmac.compare_digest(
                        candidate['source_metadata_mac'],self.control.request_source_mac(source,candidate)))
                except (TypeError,ValueError,KeyError):source_bad=True
            # Pre-marker rows are ambiguous unless the original binding has
            # no connection: registered MCP dispatch always required one.
            # Never infer a direct origin merely from a missing audit row.
            legacy_ambiguous=(candidate['source_metadata_json'] is None and
              (candidate['connection_id'] is not None or candidate['role_id']=='mcp-text-executor' or
               bool(self.db.execute("SELECT 1 FROM model_audit WHERE tenant_id=? AND ((action='MCP_REGISTERED_QUEUE' AND target_id=?) OR (action='ROLE_CONTRACT_PLANNED' AND target_id=?))",(candidate['tenant_id'],candidate['request_id'],candidate['task_id'])).fetchone())))
            is_mcp=bool(source_bad or legacy_ambiguous or source_kind=='MCP_REGISTERED_V1' or candidate['role_id']=='mcp-text-executor' or (mcp_table and self.db.execute("SELECT 1 FROM mcp_task_bindings WHERE tenant_id=? AND request_id=?",(candidate['tenant_id'],candidate['request_id'])).fetchone()) or self.db.execute("SELECT 1 FROM model_audit WHERE tenant_id=? AND action='MCP_REGISTERED_QUEUE' AND target_id=?",(candidate['tenant_id'],candidate['request_id'])).fetchone())
            task=self.control.gateway.supervisor._task(candidate['task_id'])
            fatal='MCP_REQUEST_SOURCE_INTEGRITY_HOLD' if source_bad or legacy_ambiguous else None
            if (candidate['cancel_requested'] or task['attempt_id']!=candidate['attempt_id'] or
                task['authority_state']!='VALID' or
                task['authority_valid_until'] is None or now>=task['authority_valid_until'] or
                task['authority_caller_id']!=candidate['writer_principal'] or
                task['fence']!=candidate['writer_fence'] or
                task['epoch']!=candidate['writer_epoch']):
                fatal='STALE_OR_UNAUTHORIZED'
            elif (candidate['role_phase']=='EXECUTOR' and
                    not candidate['role_writer_allowed']):
                fatal='CURRENT_WRITER_EXECUTOR_REQUIRED'
            elif candidate['config_version']!=candidate['provider_config_version']:
                fatal='PROVIDER_CONFIG_CHANGED_REQUEUE_REQUIRED'
            else:
                module=self.db.execute('''SELECT enabled,version FROM module_settings
                  WHERE tenant_id=? AND module_id='xuanjun.scheduler.kernel' ''',(
                  candidate['tenant_id'],)).fetchone()
                if module is not None and (not module['enabled'] or
                        module['version']!=candidate['module_version']):
                    fatal='MODULE_DISABLED_OR_VERSION_CHANGED'
                spec=self.db.execute('''SELECT goal,deliverables_json,acceptance_json
                  FROM task_work_specs WHERE tenant_id=? AND task_id=?''',(
                  candidate['tenant_id'],candidate['task_id'])).fetchone()
                current_spec=(hashlib.sha256(canonical(dict(spec)).encode()).hexdigest()
                              if spec is not None else None)
                if current_spec!=candidate['work_spec_sha256']:
                    fatal='WORK_SPEC_CHANGED'
                assignment=self.db.execute('''SELECT role_version FROM
                  model_assignments WHERE tenant_id=? AND task_id=? AND
                  attempt_id=? AND role_id=?''',(candidate['tenant_id'],
                  candidate['task_id'],candidate['attempt_id'],
                  candidate['role_id'])).fetchone()
                if assignment is None:fatal='ASSIGNMENT_REVOKED'
                else:
                    skills=list(self.db.execute('''SELECT b.skill_id,b.skill_version,
                      s.content_sha256,s.content_json,s.state FROM role_skill_bindings b JOIN
                      approved_skills s ON s.tenant_id=b.tenant_id AND
                      s.skill_id=b.skill_id AND s.skill_version=b.skill_version
                      WHERE b.tenant_id=? AND b.role_id=? AND b.role_version=?
                      AND b.status='APPROVED' ORDER BY b.skill_id''',(
                      candidate['tenant_id'],candidate['role_id'],
                      assignment['role_version'])))
                    snapshot_skills=[{'skill_id':x['skill_id'],'skill_version':x['skill_version'],
                      'content_sha256':x['content_sha256'],'state':x['state']} for x in skills]
                    current_skill=(hashlib.sha256(canonical(snapshot_skills).encode()).hexdigest()
                                   if skills else None)
                    if current_skill!=candidate['skill_snapshot_sha256'] or any(
                            x['state']!='APPROVED' for x in skills):
                        fatal='SKILL_SNAPSHOT_REVOKED_OR_CHANGED'
                if candidate['connection_id']:
                    connection=self.db.execute('''SELECT status,config_version,
                      provider_id FROM service_connections WHERE tenant_id=? AND
                      connection_id=?''',(candidate['tenant_id'],
                      candidate['connection_id'])).fetchone()
                    if (connection is None or connection['status']!='ACTIVE' or
                            connection['config_version']!=candidate['connection_config_version'] or
                            connection['provider_id']!=candidate['provider_id']):
                        fatal='CONNECTION_REAUTH_OR_CONFIG_CHANGED'
                instance=self.db.execute('''SELECT desired_state,state FROM
                  role_instances WHERE tenant_id=? AND instance_id=?''',(
                  candidate['tenant_id'],candidate['instance_id'])).fetchone()
                if instance is None or instance['desired_state']!='RUNNING' or \
                        instance['state'] in ('DRAINING','STOPPED'):
                    fatal='ROLE_INSTANCE_NOT_ACCEPTING'
            if fatal:
                last_limit=fatal
                if is_mcp:self._hold_mcp_request(candidate,fatal,now)
                else:
                    self.db.execute('''UPDATE model_requests SET state='HOLD',error_kind=?,
                      updated_at=? WHERE tenant_id=? AND request_id=? AND state IN
                      ('QUEUED','RETRY_WAIT')''',(fatal,now,candidate['tenant_id'],
                      candidate['request_id']));self.db.commit()
                continue
            if controlled:
                if is_mcp:
                    try:
                        if self.admission is None:raise ValueError('MCP_WORKER_TRUSTED_PLAN_REQUIRED')
                        self.admission.check(self.db,candidate,now)
                    except ValueError as exc:
                        self._hold_mcp_request(candidate,str(exc),now);continue
                return run_controlled(self,candidate,now)
            try:
                self.db.execute('BEGIN IMMEDIATE')
                fresh=self.db.execute('''SELECT state,cancel_requested FROM
                  model_requests WHERE tenant_id=? AND request_id=?''',(
                  candidate['tenant_id'],candidate['request_id'])).fetchone()
                if fresh is None or fresh['state'] not in ('QUEUED','RETRY_WAIT'):
                    raise ValueError('LOST_RACE')
                if fresh['cancel_requested']:raise ValueError('CANCELLED_BEFORE_CALL')
                if is_mcp:
                    if self.admission is None:raise ValueError('MCP_WORKER_TRUSTED_PLAN_REQUIRED')
                    self.admission.check(self.db,candidate,now)
                _secret,_version,current_generation,current_fingerprint=(
                  self.control._binding_credential(candidate['provider_id'],
                    candidate['connection_id'],candidate['base_url'],now))
                if (current_fingerprint!=candidate['credential_fingerprint'] or
                        current_generation!=candidate['credential_generation'] or
                        (candidate['connection_id'] and _version!=
                         candidate['connection_config_version'])):
                    raise ValueError('PROVIDER_CREDENTIAL_CHANGED_HOLD')
                from task_finance_lifecycle import reserve_trial
                trial=reserve_trial(self.control,candidate,candidate['attempts']+1,now)
                if trial['state'] not in ('NOT_CONNECTED','NOT_APPLICABLE','RESERVED'):
                    raise ValueError(trial['state'])
                reservation=self.control._reserve_call_locked(
                  candidate['provider_id'],candidate['model_id'],
                  candidate['request_id'],candidate['task_id'],
                  candidate['attempts']+1,candidate['expected_input_tokens'],
                  candidate['max_output_tokens'],bool(candidate['allow_paid']),
                  candidate['provider_config_version'],now,True)
                changed=self.db.execute('''UPDATE model_requests SET state='RUNNING',
                  attempts=attempts+1,lease_owner=?,lease_until=?,last_heartbeat=?,
                  updated_at=? WHERE tenant_id=? AND request_id=? AND state IN
                  ('QUEUED','RETRY_WAIT') AND cancel_requested=0''',(self.worker_id,
                  now+candidate['timeout_seconds']+5,now,now,candidate['tenant_id'],
                  candidate['request_id'])).rowcount
                if changed!=1:raise ValueError('LOST_RACE')
                self.db.execute('''INSERT INTO model_call_attempts VALUES
                  (?,?,?,?,?,?,?)''',(candidate['tenant_id'],candidate['request_id'],
                  candidate['attempts']+1,candidate['provider_id'],
                  candidate['model_id'],self.worker_id,now))
                self.db.execute('''UPDATE role_instances SET state='RUNNING',
                  current_request_id=?,last_checkpoint_json=?,updated_at=? WHERE
                  tenant_id=? AND instance_id=? AND desired_state='RUNNING' ''',(
                  candidate['request_id'],canonical({'state':'CALL_RESERVED',
                  'request_id':candidate['request_id'],'attempt_number':
                  candidate['attempts']+1}),now,candidate['tenant_id'],
                  candidate['instance_id']))
                self.db.commit();row=candidate;reserved_secret=_secret;break
            except ValueError as exc:
                self.db.rollback();last_limit=str(exc)
                if str(exc) in ('TRIAL_ENDED_TIME','TRIAL_ENDED_QUOTA'):
                    from task_finance_lifecycle import trial_notice
                    with self.db:trial_notice(self.control,candidate,trial)
                if str(exc) not in ('LOCAL_RPM_LIMIT','LOCAL_TPM_LIMIT',
                                    'LOCAL_CONCURRENCY_LIMIT','TRIAL_IN_FLIGHT','CIRCUIT_OPEN',
                                    'TENANT_BUDGET_EXHAUSTED','TASK_BUDGET_EXHAUSTED'):
                    if is_mcp:self._hold_mcp_request(candidate,str(exc),now)
                    else:
                        self.db.execute('''UPDATE model_requests SET state='HOLD',
                          error_kind=?,updated_at=? WHERE tenant_id=? AND request_id=?
                          AND state IN ('QUEUED','RETRY_WAIT')''',(str(exc),now,
                          candidate['tenant_id'],candidate['request_id']));self.db.commit()
                continue
        if row is None:
            if reconciliation is not None:return reconciliation
            return {'state':last_limit if last_limit=='CIRCUIT_OPEN' else
                    ('HOLD' if last_limit not in (None,'LOCAL_RPM_LIMIT',
                    'LOCAL_TPM_LIMIT','LOCAL_CONCURRENCY_LIMIT','TRIAL_IN_FLIGHT',
                    'TENANT_BUDGET_EXHAUSTED','TASK_BUDGET_EXHAUSTED') else
                    'QUEUED_LIMIT'),'reason':last_limit}
        # Re-read at the final local boundary too. Revocation after a committed
        # reservation but before the call is a known no-call hold, not UNKNOWN.
        if is_mcp:
            try:
                self.db.execute('BEGIN IMMEDIATE')
                self.admission.check(self.db,row,self.clock())
                current=self.db.execute("SELECT state,lease_owner,attempts,cancel_requested FROM model_requests WHERE tenant_id=? AND request_id=?",(row['tenant_id'],row['request_id'])).fetchone()
                if current is None or tuple(current)!=('RUNNING',self.worker_id,row['attempts']+1,0):
                    raise ValueError('MCP_WORKER_RESERVATION_CHANGED')
                self.db.commit()
            except ValueError as exc:
                self.db.rollback()
                self.db.execute('BEGIN IMMEDIATE')
                try:
                    changed=self.db.execute("UPDATE model_requests SET state='HOLD',error_kind='MCP_WORKER_AUTHORITY_CHANGED',lease_owner=NULL,lease_until=NULL,updated_at=? WHERE tenant_id=? AND request_id=? AND state='RUNNING' AND lease_owner=? AND attempts=?",(self.clock(),row['tenant_id'],row['request_id'],self.worker_id,row['attempts']+1)).rowcount
                    if changed:
                        self.control._settle_reservation_locked(reservation['reservation_id'],'CANCELLED',self.clock(),UNKNOWN,None)
                        self._emit_mcp_hold_locked(row,'MCP_WORKER_AUTHORITY_CHANGED',self.clock())
                    self.db.commit()
                except Exception:self.db.rollback();raise
                return {'request_id':row['request_id'],'state':'HOLD' if changed else UNKNOWN,'reason':'MCP_WORKER_AUTHORITY_CHANGED' if changed else 'MCP_WORKER_RESERVATION_CHANGED'}
        secret=reserved_secret
        payload=json.loads(row['payload_json'])
        adapter=self.adapters[row['adapter_type']]
        try:
            result=adapter.invoke(row['base_url'],secret,row['model_id'],
                                  payload['messages'],row['timeout_seconds'],
                                  row['max_output_tokens'])
        except ProviderError as exc:
            attempts=row['attempts']+1
            if exc.kind in ('TIMEOUT_UNKNOWN','TRANSPORT_UNKNOWN'):
                stored=self._finish(row,UNKNOWN,exc.kind,None,now,
                                    reservation['reservation_id'])
                return {'request_id':row['request_id'],'state':UNKNOWN,
                        'error':exc.kind if stored else 'LATE_WORKER_RESULT_REJECTED'}
            if exc.kind=='RATE_LIMIT' and attempts<=row['retry_limit']:
                self.db.execute('BEGIN IMMEDIATE')
                cancelled=self.db.execute('''SELECT cancel_requested FROM model_requests
                  WHERE tenant_id=? AND request_id=?''',(row['tenant_id'],
                  row['request_id'])).fetchone()['cancel_requested']
                next_state='CANCELLED' if cancelled else 'RETRY_WAIT'
                changed=self.db.execute('''UPDATE model_requests SET state=?,
                  error_kind=?,next_attempt_at=?,lease_owner=NULL,
                  lease_until=NULL,updated_at=? WHERE tenant_id=?
                  AND request_id=? AND state='RUNNING' AND lease_owner=?
                  AND attempts=?''',
                  (next_state,'CANCELLED_AFTER_RATE_LIMIT' if cancelled else exc.kind,
                  now+min(60,2**attempts),now,
                  row['tenant_id'],row['request_id'],self.worker_id,
                  row['attempts']+1)).rowcount
                if changed==1:
                    self.control._settle_reservation_locked(
                      reservation['reservation_id'],'CANCELLED' if cancelled else
                      'SETTLED',now,UNKNOWN,None)
                    self.db.execute('''INSERT INTO model_usage_attempts(tenant_id,request_id,attempt_number,provider_id,model_id,input_tokens,output_tokens,cost_state,cost_value,outcome,observed_at) VALUES
                      (?,?,?,?,?,?,?,?,?,?,?)''',(row['tenant_id'],row['request_id'],
                      row['attempts']+1,row['provider_id'],row['model_id'],None,
                      None,UNKNOWN,None,next_state,now))
                self.db.commit()
                if changed!=1:
                    return {'request_id':row['request_id'],'state':UNKNOWN,
                            'error':'LATE_WORKER_RESULT_REJECTED'}
                return {'request_id':row['request_id'],'state':next_state,'error':exc.kind}
            # Any 5xx is an already-sent POST with an unknown side effect.
            terminal=UNKNOWN if exc.kind=='HTTP' else 'FAILED'
            stored=self._finish(row,terminal,exc.kind,None,now,
                                reservation['reservation_id'])
            return {'request_id':row['request_id'],
                    'state':terminal if stored else UNKNOWN,
                    'error':exc.kind if stored else 'LATE_WORKER_RESULT_REJECTED'}
        cancel=self.db.execute('''SELECT cancel_requested FROM model_requests
          WHERE tenant_id=? AND request_id=?''',(row['tenant_id'],
          row['request_id'])).fetchone()
        final_state=('CANCELLED' if cancel and cancel['cancel_requested'] else
                     'SUCCEEDED')
        final_error=('CANCELLED_DURING_CALL_RESULT_RETAINED' if
                     final_state=='CANCELLED' else None)
        stored=self._finish(row,final_state,final_error,result,now,
                            reservation['reservation_id'])
        return {'request_id':row['request_id'],
                'state':final_state if stored else UNKNOWN,
                'error':final_error if stored else 'LATE_WORKER_RESULT_REJECTED'}

    def _finish(self,row,state,error,result,now,reservation_id=None):
        usage=(result or {}).get('usage',{})
        prices=(row['provider_price'],row['model_price'])
        usage_complete=(usage.get('input_tokens') is not None and
                        usage.get('output_tokens') is not None)
        if result is None or not usage_complete or UNKNOWN in prices:
            cost_state=UNKNOWN;cost_value=None
        elif 'KNOWN_PAID' in prices:
            if row['input_unit_cost'] is None or row['output_unit_cost'] is None:
                cost_state=UNKNOWN;cost_value=None
            else:
                cost_state='KNOWN'
                cost_value=(usage.get('input_tokens',0) * row['input_unit_cost'] +
                            usage.get('output_tokens',0) * row['output_unit_cost'])
        else:
            cost_state='KNOWN_ZERO';cost_value=0
        self.db.execute('BEGIN IMMEDIATE')
        with self.db:
            changed=self.db.execute('''UPDATE model_requests SET state=?,result_json=?,
              error_kind=?,lease_owner=NULL,lease_until=NULL,updated_at=?
              WHERE tenant_id=? AND request_id=? AND state='RUNNING' AND
              lease_owner=? AND attempts=?''',
              (state,canonical(result) if result else None,error,now,
               row['tenant_id'],row['request_id'],self.worker_id,
               row['attempts']+1)).rowcount
            if changed!=1:
                return False
            if reservation_id is None:
                raise ValueError('CALL_RESERVATION_REQUIRED')
            self.control._settle_reservation_locked(reservation_id,'SETTLED',now,
                                                    cost_state,cost_value)
            self.db.execute('''INSERT INTO model_usage_attempts(tenant_id,request_id,attempt_number,provider_id,model_id,input_tokens,output_tokens,cost_state,cost_value,outcome,observed_at) VALUES
              (?,?,?,?,?,?,?,?,?,?,?)''',(row['tenant_id'],row['request_id'],
              row['attempts']+1,row['provider_id'],row['model_id'],
              usage.get('input_tokens') if result else None,
              usage.get('output_tokens') if result else None,cost_state,
              cost_value,state,now))
            from task_finance_metering import runtime_observe
            runtime_observe(self.control,row,row['attempts']+1,result or {},state,'DIRECT')
            self.db.execute('''UPDATE model_usage_attempts SET task_id=?,attempt_id=?,
              cached_tokens=?,reasoning_tokens=?,cost_basis=?,currency=?,price_version=?
              WHERE tenant_id=? AND request_id=? AND attempt_number=?''',(
              row['task_id'],row['attempt_id'],usage.get('cached_tokens'),
              usage.get('reasoning_tokens'),
              'CATALOG_ESTIMATE' if cost_state=='KNOWN' else
              'CATALOG_FREE' if cost_state=='KNOWN_ZERO' else None,
              row['currency'],row['price_version'],row['tenant_id'],
              row['request_id'],row['attempts']+1))
            if usage_complete:
                self.db.execute('''INSERT OR REPLACE INTO model_usage_events(tenant_id,request_id,provider_id,model_id,input_tokens,output_tokens,cost_state,cost_value,outcome,observed_at) VALUES
                  (?,?,?,?,?,?,?,?,?,?)''',(row['tenant_id'],row['request_id'],
                   row['provider_id'],row['model_id'],usage['input_tokens'],
                   usage['output_tokens'],cost_state,cost_value,state,now))
                self.db.execute('''UPDATE model_usage_events SET cached_tokens=?,
                  reasoning_tokens=? WHERE tenant_id=? AND request_id=?''',(
                  usage.get('cached_tokens'),usage.get('reasoning_tokens'),
                  row['tenant_id'],row['request_id']))
            self.db.execute('''UPDATE role_instances SET state=CASE WHEN
              desired_state='STOPPED' THEN 'STOPPED' ELSE 'IDLE' END,
              current_request_id=CASE WHEN ? IN ('FAILED','UNKNOWN') THEN
              current_request_id ELSE NULL END,last_checkpoint_json=?,updated_at=? WHERE
              tenant_id=? AND instance_id=? AND current_request_id=?''',(
              state,canonical({'state':state,'request_id':row['request_id'],
              'error_kind':error,'result_present':result is not None}),now,
              row['tenant_id'],row['instance_id'],row['request_id']))
            if state=='SUCCEEDED':
                self.db.execute('''UPDATE model_providers SET failure_count=0,
                  circuit_state='CLOSED',next_probe_at=NULL,updated_at=? WHERE
                  tenant_id=? AND provider_id=?''',
                  (now,row['tenant_id'],row['provider_id']))
            elif state=='FAILED':
                self.db.execute('''UPDATE model_providers SET
                  failure_count=failure_count+1,circuit_state=CASE WHEN
                  failure_count+1>=3 THEN 'OPEN' ELSE circuit_state END,
                  next_probe_at=CASE WHEN failure_count+1>=3 THEN ? ELSE
                  next_probe_at END,updated_at=? WHERE tenant_id=? AND
                  provider_id=?''',(now+60,now,row['tenant_id'],row['provider_id']))
        return True
