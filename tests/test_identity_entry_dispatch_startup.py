"""Original entry/host/HTTP, synthetic signed inputs and temp ledger only.
No production binding, provider execution, identity substitution or deployment.
"""
import base64
import contextlib
import hashlib
import http.client
import io
import json
from pathlib import Path
import threading
import time
import sqlite3
import os
import stat
import sys
import cryptography
import unittest
from unittest.mock import patch
from urllib.parse import urlencode,parse_qs,urlsplit
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from host_principal_bindings import sign_principal_binding,fingerprint_of
import task_center_app as app
import task_center_development_identity_entry as entry
import test_registered_dispatch as fixtures


class IdentityEntryDispatchStartup(unittest.TestCase):
    def setUp(self):
        self.f=fixtures.RegisteredDispatchTests();self.f.setUp();self.addCleanup(self.f.tearDown)
        self.m=self.f.fixture;self.root=Path(self.m.root)
        self.m.server.shutdown();self.m.server.server_close();self.m.thread.join(2)
        self._prepare_inputs()

    def _prepare_inputs(self,lifecycle_root=None,ledger_root=None):
        self.cfg=dict(schema_version=1,enabled=True,bindings=[dict(
            tenant_id='tenant-a',principal_id='developer-1',project_id='demo-project',task_id='demo-b',
            spec_sha256=self.m.supervisor._task('demo-b')['spec_sha256'],checkpoint_sha256='b'*64,
            contract_sha256='c'*64,role_id='developer',role_version='v1',phase='EXECUTOR',review_kind=None,
            authority_identity={'issuer':'fixture','subject':'fixture-developer'},
            actions=['task_development_apply','task_development_status'],candidate_root=None,executor_profile=None)],
            review_keyring_file=None,writer_context_file=None)
        self.private=Ed25519PrivateKey.generate()
        self.key=self.write('synthetic-private.pem',self.private.private_bytes(serialization.Encoding.PEM,
            serialization.PrivateFormat.PKCS8,serialization.NoEncryption()))
        self.anchor=self.write('synthetic-anchor.pem',self.private.public_key().public_bytes(
            serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo))
        self.source=self.root/'synthetic-source.json';self.write_source()
        self.dev=self.write('development.json',self.cfg)
        lifecycle=self.root/'lifecycle' if lifecycle_root is None else Path(lifecycle_root)
        (lifecycle/'artifacts').mkdir(parents=True)
        ledger=self.root/'ledger' if ledger_root is None else Path(ledger_root)
        ledger.mkdir(mode=0o700)
        self.host_config=dict(schema_version=1,enabled=True,tenant_id='tenant-a',issuer='fixture-source',
            lifecycle_root=str(lifecycle),ledger_root=str(ledger),namespace='fixture-ledger',writer='fixture-writer',
            contracts=list(self.f.role_contract.contracts),intake_plans=[])
        self.host=self.write('handoff.json',self.host_config)
        dispatch=json.loads(json.dumps(self.f.host_config));dispatch['bindings'][0]['principal_id']='developer-1'
        self.dispatch=self.write('dispatch.json',dispatch)
        self.authority=self.write('authority.fixture',b'0123456789abcdef0123456789abcdef')
        self.master=self.write('model.fixture',self.m.master)
        # FORMAL schema on this throwaway fixture only. Never change real DB profile.
        self.m.control.db.execute("UPDATE authority_runtime_profile SET profile='FORMAL'");self.m.control.db.commit()
        self.args=['--anchor-public-key-file',str(self.anchor),'--host-provenance-config-file',str(self.source),
            '--mcp-development-config-file',str(self.dev),'--handoff-runtime-config-file',str(self.host),
            '--mcp-dispatch-config-file',str(self.dispatch),'--db',self.m.db,'--tenant','tenant-a',
            '--enable-mcp','--host','127.0.0.1','--port','0','--external-origin','https://fixture.example',
            '--test-authority-key-file',str(self.authority),'--model-master-key-file',str(self.master)]
        self.observed=[];self.captured={}

    def write(self,name,value):
        p=self.root/name;p.write_bytes(value if isinstance(value,bytes) else json.dumps(value).encode());p.chmod(0o600);return p

    def write_source(self):
        binding=sign_principal_binding(str(self.key),'developer','fixture-developer','tenant-a',
            'developer-1','demo-b',time.time()+3600)
        self.write(self.source.name,dict(kind='TC_HOST_PROVENANCE_CONFIG_V1',tenant_id='tenant-a',task_id='demo-b',
            trust_root_fingerprint=fingerprint_of(self.private.public_key()),principals=[dict(username='synthetic-dev',
            secret_sha256=hashlib.sha256(b'synthetic-password').hexdigest(),role='developer',binding=binding)]))

    def request(self,server,path,method='GET',body=None,headers=None):
        result=[];errors=[]
        def handle():
            try:server.handle_request()
            except BaseException as exc:errors.append(exc)
        t=threading.Thread(target=handle);t.start()
        c=http.client.HTTPConnection('127.0.0.1',server.server_port,timeout=5)
        try:
            h={'Host':'fixture.example','Origin':'https://fixture.example'};h.update(headers or {})
            c.request(method,path,body,h);r=c.getresponse();raw=r.read();result=(r.status,r.headers,raw)
        finally:c.close();t.join(6)
        self.assertFalse(t.is_alive());self.assertFalse(errors)
        self.observed.append(dict(method=method,path=path.split('?')[0],status=result[0]))
        return result

    def json_request(self,server,path,body,headers=None):
        h={'Content-Type':'application/json'};h.update(headers or {})
        status,heads,raw=self.request(server,path,'POST',json.dumps(body).encode(),h)
        return status,heads,json.loads(raw)

    def token(self,server):
        status,heads,login=self.json_request(server,'/api/session/login',dict(username='synthetic-dev',password='synthetic-password'))
        self.assertEqual(status,200);self.assertEqual(login['roles'],['TASK_EXECUTOR'])
        cookie=heads.get_all('Set-Cookie')[0].split(';',1)[0]
        redirect='https://chatgpt.com/connector_platform_oauth_redirect'
        status,_,client=self.json_request(server,'/oauth/register',{'redirect_uris':[redirect]});self.assertEqual(status,201)
        verifier='z'*64;challenge=base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip('=')
        resource='https://fixture.example/mcp'
        query=dict(response_type='code',client_id=client['client_id'],redirect_uri=redirect,
            code_challenge=challenge,code_challenge_method='S256',state='fixture',resource=resource,scope='task:read task:submit')
        status,heads,_=self.request(server,'/oauth/authorize?'+urlencode(query),headers={'Cookie':cookie})
        self.assertIn(status,(302,303));code=parse_qs(urlsplit(heads['Location']).query)['code'][0]
        exchange=dict(grant_type='authorization_code',code=code,client_id=client['client_id'],redirect_uri=redirect,
            code_verifier=verifier,resource=resource)
        status,_,raw=self.request(server,'/oauth/token','POST',urlencode(exchange).encode(),
            {'Content-Type':'application/x-www-form-urlencoded'})
        self.assertEqual(status,200);return json.loads(raw)['access_token']

    def invoke(self,serve,args=None):
        original=app.make_server
        def make(*a,**kw):
            self.captured.update(kw);return original(*a,**kw)
        with patch.object(app,'make_server',side_effect=make),patch.object(app.TaskCenterHTTPServer,'serve_forever',serve),                contextlib.redirect_stdout(io.StringIO()):
            return entry.main(self.args if args is None else args)

    def test_source_entry_consumes_original_host_contract_and_dispatcher(self):
        def serve(server):
            self.assertIsNotNone(self.captured.get('handoff_host'))
            token=self.token(server)
            def rpc(name,args):
                return self.json_request(server,'/mcp',dict(jsonrpc='2.0',id=1,method='tools/call',
                    params=dict(name=name,arguments=args)),{'Authorization':'Bearer '+token})
            identity=dict(task_id='demo-b',attempt_id='attempt-b',role_id='developer')
            status,_,value=rpc('task_assign_role',identity)
            self.assertEqual(status,200,value)
            value=json.loads(value['result']['content'][0]['text']);self.assertEqual(value['state'],'ASSIGNED')
            status,_,value=rpc('task_assign_role',identity)
            self.assertEqual(status,200);self.assertTrue(json.loads(value['result']['content'][0]['text'])['duplicate'])
            status,_,value=rpc('task_dispatch',dict(identity,input_text='synthetic no execution',idempotency_key='fixture',max_output_tokens=16))
            self.assertEqual(status,400);self.assertIn('MCP_DISPATCH_WORKER_DISABLED',json.dumps(value))
            self.assertIsNone(server.mcp_worker);self.assertIsNone(server.codex_worker)
        self.assertEqual(self.invoke(serve),0)
        self.assertEqual(self.m.control.db.execute('SELECT count(*) FROM model_assignments').fetchone()[0],1)
        self.assertEqual(self.m.control.db.execute('SELECT count(*) FROM model_requests').fetchone()[0],0)
        with self.assertRaises(sqlite3.ProgrammingError):self.captured['handoff_host'].db.execute('SELECT 1')
        print('TRACE '+json.dumps(dict(entry='identity_entry.main -> handoff_launch.main -> runtime.main -> app.main',
            observations=self.observed,assignment_rows=1,model_requests=0,workers_started=0,real_agent_execution=False,
            python=sys.executable,cryptography=cryptography.__version__)))

    def test_wrong_tenant_original_host_gate_stops_before_listener(self):
        self.host_config['tenant_id']='wrong-tenant';self.write(self.host.name,self.host_config)
        with patch.object(app,'make_server',side_effect=AssertionError('LISTENER_FORBIDDEN')):
            with self.assertRaisesRegex(ValueError,'HANDOFF_RUNTIME_TENANT_MISMATCH'):entry.main(self.args)

    def test_unsigned_source_still_rejected_before_listener(self):
        value=json.loads(self.source.read_text())
        value['principals'][0]['binding']={'kind':'UNSIGNED_FIXTURE'}
        self.write(self.source.name,value)
        with patch.object(app,'make_server',side_effect=AssertionError('LISTENER_FORBIDDEN')):
            with self.assertRaises(ValueError):entry.main(self.args)

    def test_disabled_host_does_not_fall_back_to_unsigned_runtime(self):
        self.write(self.host.name,dict(schema_version=1,enabled=False))
        with patch.object(app,'make_server',side_effect=AssertionError('LISTENER_FORBIDDEN')):
            with self.assertRaisesRegex(ValueError,'TRUSTED_FORMAL_ADAPTERS_REQUIRE_ENABLED_RUNTIME'):
                entry.main(self.args)

    def test_no_handoff_selector_preserves_original_development_entry(self):
        args=list(self.args);at=args.index('--handoff-runtime-config-file');del args[at:at+2]
        def serve(server):
            self.assertIsNone(self.captured.get('handoff_host'))
            self.assertIsNotNone(self.captured.get('mcp_development_host'))
            status,_,value=self.json_request(server,'/api/session/login',dict(username='synthetic-dev',password='wrong'))
            self.assertEqual(status,401)
            status,_,value=self.json_request(server,'/api/session/login',dict(username='synthetic-dev',password='synthetic-password'))
            self.assertEqual(status,200);self.assertEqual(value['roles'],['TASK_EXECUTOR'])
        self.assertEqual(self.invoke(serve,args),0)

def prepare_only(output_root, *, entry_script=None):
    """Export the existing synthetic fixture inputs; do not start any server/task.

    output_root is a NEW private child below the caller's approved preparation
    directory. Existing outputs are never overwritten. No production source,
    binding, credential, DB or identity is requested or created by this fixture.
    """
    output=Path(output_root).resolve()
    output.mkdir(mode=0o700)
    inputs=output/'input';inputs.mkdir(mode=0o700)
    fixture=IdentityEntryDispatchStartup()
    fixture.f=fixtures.RegisteredDispatchTests()
    fixture.f.prepare_only(output/'data')
    fixture.m=fixture.f.fixture;fixture.root=inputs
    try:
        fixture._prepare_inputs(lifecycle_root=output,ledger_root=output/'ledger')
        task_state=fixture.m.supervisor._task('demo-b')['state']
        args=list(fixture.args)
        source_root=Path(__file__).resolve().parents[1]
        entry_path=str(entry_script or source_root/'scripts/task_center_development_identity_entry.py')
        argv=[sys.executable,'-B',entry_path]+args
        def export(name,value):
            path=output/name;path.write_text(json.dumps(value,indent=2));path.chmod(0o600)
            return str(path)
        argv_file=export('startup-argv.json',argv)
        host_map=export('host-map.json',dict(kind='SYNTHETIC_FIXTURE_NOT_FORMAL_AUTHORIZATION',
            source=str(fixture.source),anchor=str(fixture.anchor),development=str(fixture.dev),
            host=str(fixture.host),dispatch=str(fixture.dispatch),db=fixture.m.db,
            task_id='demo-b',attempt_id='attempt-b',tenant_id='tenant-a',principal_id='developer-1',
            entry_script=entry_path,host_bind='127.0.0.1',port=0))
    finally:
        fixture.f.close_prepared()
    for path in output.rglob('*'):
        path.chmod(0o700 if path.is_dir() else 0o600)
    files=[dict(path=str(p.relative_to(output)),sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
                bytes=p.stat().st_size,mode=format(stat.S_IMODE(p.stat().st_mode),'04o'))
           for p in sorted(output.rglob('*')) if p.is_file()]
    dependencies={};fixed_release_dependencies={}
    runtime_root=Path(entry_path).resolve().parents[1]
    for module in list(sys.modules.values()):
        path=getattr(module,'__file__',None)
        if path and Path(path).resolve().is_relative_to(source_root) and Path(path).suffix=='.py':
            path=Path(path).resolve()
            dependencies[str(path.relative_to(source_root))]=hashlib.sha256(path.read_bytes()).hexdigest()
        elif path and Path(path).resolve().is_relative_to(runtime_root) and Path(path).suffix=='.py':
            path=Path(path).resolve()
            fixed_release_dependencies[str(path)]=hashlib.sha256(path.read_bytes()).hexdigest()
    manifest=dict(kind='TC_D304_SYNTHETIC_PREPARE_ONLY_V1',formal_identity=False,
        production_authorization=False,synthetic_signature_fixture=True,
        servers_created=0,workers_started=0,model_network_calls=0,business_network_calls=0,
        task_start_performed=False,prepared_task_state=task_state,
        task_activation_deferred_to_authorized_phase=True,
        synthetic_qualification='Original in-process QualifiedAdapter fixture only; no real model/provider',
        argv_file=argv_file,host_map_file=host_map,output_root=str(output),files=files,
        dependency_source_files=dependencies,fixed_release_loaded_files=fixed_release_dependencies,
        python=sys.executable,cryptography=cryptography.__version__,
        existing_test_setUp_not_called=True)
    export('PREPARATION-MANIFEST.json',manifest)
    return manifest


if __name__=='__main__':unittest.main()
