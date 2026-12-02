"""One isolated Linux ledger: real HTTP dispatch -> guarded worker -> result -> recovery.
Synthetic TEST_ONLY host/OAuth/provider only, NOT a live Agent or formal login.
The original production task is a reference in the assistance request, never submitted.
"""
import base64
import hashlib
import json
from pathlib import Path
import sqlite3
import threading
import time
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, build_opener, ProxyHandler

import test_registered_dispatch as fixture
from task_center_app import make_server
from task_center_handoff_host import HandoffHost, HostAuthAdapter
from task_center_mcp_auth import MCPAuthorizationStore
from task_center_session_auth import FileTestIdentityProvider, SessionStore, password_hash
from task_center_mcp_completion import CandidateLifecycleMCP
from reusable_task_gateway import GatewayKernel
from model_orchestration import ModelControl

ORIGINAL = 'tc-real-development-20261123-4d99c26f2b07'

class SameTaskTrace(unittest.TestCase):
    def test_http_dispatch_same_request_terminal_recovery_and_readback(self):
        assembly = fixture.RegisteredDispatchTests()
        assembly.setUp(); self.addCleanup(assembly.tearDown)
        f = assembly.fixture
        # The existing TEST_ONLY controller OAuth entry scopes to project-mcp.
        # Align this temporary graph and host policy before any assignment;
        # never change a token's claims or bypass the project check.
        from task_center_role_contract import RoleContractResolver
        f.control.db.execute("UPDATE gateway_task_metadata SET project_id='project-mcp' WHERE task_id IN ('demo-a','demo-b')")
        f.control.db.commit()
        assembly.host_config['bindings'][0]['project_id']='project-mcp'
        assembly.host_identity['project_id']='project-mcp'
        assembly.role_contract=RoleContractResolver(f.control.db,
            [dict(c,project_id='project-mcp') for c in assembly.role_contract.contracts],[])
        trace = []
        class Provider:
            calls = 0
            def invoke(provider, *args, **kwargs):
                provider.calls += 1
                # First isolated assistance action: correlate the received input
                # with the original work reference; no production lookup/action.
                self.assertIn(ORIGINAL, json.dumps(args))
                trace.append('ISOLATED_PROVIDER_RECEIVED_ORIGINAL_REFERENCE')
                return dict(content=json.dumps(dict(original_task_reference=ORIGINAL,
                    action='isolated source assistance',agent_is_stub=True)),
                    usage=dict(input_tokens=3,output_tokens=2,total_tokens=5),
                    provider_request_id='isolated-assistance-receipt')
        provider = Provider()
        def connect():
            db=sqlite3.connect(f.db); db.row_factory=sqlite3.Row; return db
        users=Path(f.root)/'test-users.json'
        users.write_text(json.dumps(dict(users=dict(fixture=dict(enabled=True,
            password_hash=password_hash('isolated-only'),tenant_id='tenant-a',
            principal_id='admin:owner',roles=['TASK_CENTER_ADMIN'])))))
        users.chmod(0o600)
        class Adapter(HostAuthAdapter): pass
        host=HandoffHost(f.control.db,'tenant-a','isolated-test-only',Adapter(),
            mcp_config=assembly.host_config,role_contract=assembly.role_contract)
        origin='https://isolated-dispatch.example.invalid'
        server=make_server(f.db,fixture.fixtures.KEY,'tenant-a','fixture',port=0,
            model_master_key=f.master,identity_provider=FileTestIdentityProvider(str(users)),
            session_store=SessionStore(connect,'tenant-a'),external_origin=origin,
            outbound_enabled=False,mcp_enabled=True,mcp_model_worker_enabled=True,
            mcp_dispatch_config=assembly.host_config,handoff_host=host,
            mcp_worker_adapters={'openai-compatible':provider})
        thread=threading.Thread(target=server.serve_forever,daemon=True);thread.start()
        def cleanup():
            server.mcp_worker.stop();server.shutdown();server.server_close();thread.join(2)
        self.addCleanup(cleanup)
        oauth=MCPAuthorizationStore(connect,'tenant-a',origin,origin+'/mcp')
        redirect='https://chatgpt.com/connector_platform_oauth_redirect'
        client=oauth.register(dict(redirect_uris=[redirect]))
        verifier='v'*64
        challenge=base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip('=')
        location=oauth.authorize(dict(principal_id='admin:owner'),dict(response_type='code',
            client_id=client['client_id'],redirect_uri=redirect,code_challenge=challenge,
            code_challenge_method='S256',state='isolated',resource=origin+'/mcp',scope='task:read task:submit'))
        token=oauth.exchange(dict(grant_type='authorization_code',
            code=parse_qs(urlsplit(location).query)['code'][0],client_id=client['client_id'],
            redirect_uri=redirect,code_verifier=verifier,resource=origin+'/mcp'))['access_token']
        def rpc(name,args):
            request=Request('http://127.0.0.1:%d/mcp'%server.server_port,
                data=json.dumps(dict(jsonrpc='2.0',id=1,method='tools/call',
                    params=dict(name=name,arguments=args))).encode(),headers={
                    'Host':'isolated-dispatch.example.invalid','Content-Type':'application/json',
                    'Authorization':'Bearer '+token})
            with build_opener(ProxyHandler({})).open(request,timeout=5) as response:
                self.assertEqual(response.status,200)
                value=json.load(response)
            return json.loads(value['result']['content'][0]['text'])
        decoded=oauth.authenticate('Bearer '+token,'task:submit')
        pins=assembly.role_contract.contracts[0]
        meta=f.control.db.execute("SELECT tenant_id,project_id FROM gateway_task_metadata WHERE task_id='demo-b'").fetchone()
        role=f.control.db.execute("SELECT version,capabilities_json FROM role_templates WHERE tenant_id='tenant-a' AND role_id='developer'").fetchone()
        matches=dict(tenant=decoded['tenant_id']==pins['tenant_id']==meta['tenant_id'],
            project=decoded['project_id']==pins['project_id']==meta['project_id'],
            principal=decoded['principal_id']==assembly.host_config['bindings'][0]['principal_id'],
            task=pins['task_id']==assembly.identity['task_id'],
            attempt=pins['attempt_id']==assembly.identity['attempt_id'],
            spec_sha256=pins['task_spec_sha256']==f.supervisor._task('demo-b')['spec_sha256'],
            role=pins['role_id']==assembly.identity['role_id'],
            role_version=pins['role_version']==role['version'],
            role_scope=pins['role_scope']==sorted(json.loads(role['capabilities_json'])),
            provider=pins['provider_id']==assembly.binding['developer']['provider_id'])
        self.assertTrue(all(matches.values()),matches)
        self.assertEqual(rpc('task_assign_role',assembly.identity)['state'],'ASSIGNED')
        trace.append('HTTP_ROLE_ASSIGNED')
        args=dict(assembly.dispatch,input_text='Assist original source task '+ORIGINAL+'; isolated only')
        queued=rpc('task_dispatch',args);trace.append('HTTP_QUEUE_ADMITTED')
        duplicate=rpc('task_dispatch',args)
        self.assertTrue(duplicate['duplicate']);self.assertEqual(queued['request_id'],duplicate['request_id'])
        read=dict(task_id='demo-b',attempt_id='attempt-b',request_id=queued['request_id'])
        deadline=time.monotonic()+8
        while True:
            status=rpc('task_dispatch_status',read)
            if status['request_state']=='SUCCEEDED': break
            self.assertLess(time.monotonic(),deadline,status);time.sleep(.05)
        server.mcp_worker.stop()
        self.assertEqual(provider.calls,1)
        self.assertEqual(status['attempts'],1)
        trace.append('HTTP_RESULT_READBACK_SUCCEEDED')
        with connect() as db:
            raw=db.execute('SELECT result_json FROM model_requests WHERE request_id=?',(read['request_id'],)).fetchone()[0]
        self.assertIn(ORIGINAL,raw)
        artifact=hashlib.sha256(raw.encode()).hexdigest()
        # Dispatch resolves the one current provider/role assignment. Review
        # postings are registered after execution, before candidate review.
        for role, phase, kind in [('qa','REVIEWER','QA'),('security','REVIEWER','SECURITY'),('acceptor','ACCEPTOR',None)]:
            f.role(role,phase,['code'],False,kind)
            f.control.assign('demo-b',role,'v1',role)
        checklist=f.checklist_sha()
        bindings={}
        for role,principal,phase,kind,action in [('developer','developer-1','EXECUTOR',None,'task_submit_candidate'),
            ('qa','qa','REVIEWER','QA','task_review_candidate'),
            ('security','security','REVIEWER','SECURITY','task_review_candidate'),
            ('acceptor','acceptor','ACCEPTOR',None,'task_accept_candidate')]:
            bindings[role]=dict(tenant_id='tenant-a',principal_id=principal,project_id='project-mcp',
                role_id=role,role_version='v1',phase=phase,review_kind=kind,actions=[action,'task_candidate_status'])
        def lifecycle(role):
            b=bindings[role]
            control=ModelControl(f.gateway,f.authority.issue('tenant-a',b['principal_id']),f.master)
            # Existing TEST_ONLY lifecycle seam, not enforced formal host acceptance.
            return CandidateLifecycleMCP(control,b,str(Path(f.root)/'locks'))
        identity=dict(task_id='demo-b',attempt_id='attempt-b')
        cid=lifecycle('developer').call('task_submit_candidate',dict(identity,
            artifact_sha256=artifact,checklist_sha256=checklist))['candidate_id']
        for role in ('qa','security'):
            lifecycle(role).call('task_review_candidate',dict(identity,candidate_id=cid,findings=[],passed=True))
        accept=lifecycle('acceptor');accept_args=dict(identity,candidate_id=cid)
        with patch.object(GatewayKernel,'save_checkpoint',side_effect=RuntimeError('isolated-stop-after-terminal')):
            with self.assertRaisesRegex(RuntimeError,'isolated-stop-after-terminal'):
                accept.call('task_accept_candidate',accept_args)
        trace.append('SAME_TASK_TERMINAL_CHECKPOINT_INTERRUPTION')
        self.assertEqual(accept.call('task_accept_candidate',accept_args)['state'],'ACCEPTED')
        self.assertTrue(accept.call('task_accept_candidate',accept_args)['duplicate'])
        trace.append('SAME_CANDIDATE_CONTROLLED_RECOVERY_NO_REEXECUTION')
        with connect() as db:
            task=dict(db.execute("SELECT task_id,attempt_id,state,authority_state FROM tasks WHERE task_id='demo-b'").fetchone())
            request=dict(db.execute('SELECT request_id,task_id,attempt_id,state,attempts,result_json FROM model_requests WHERE request_id=?',(read['request_id'],)).fetchone())
            terminal=db.execute("SELECT count(*) FROM events WHERE task_id='demo-b' AND event_id='terminal-attempt-b'").fetchone()[0]
            releases=db.execute("SELECT count(*) FROM gateway_resource_releases WHERE task_id='demo-b'").fetchone()[0]
            candidate=dict(db.execute('SELECT task_id,attempt_id,candidate_id,state,artifact_sha256 FROM delivery_candidates WHERE candidate_id=?',(cid,)).fetchone())
        self.assertEqual((candidate['task_id'],candidate['attempt_id'],candidate['state'],candidate['artifact_sha256']),
                         ('demo-b','attempt-b','ACCEPTED',artifact))
        self.assertEqual((task['state'],task['authority_state']),('SUCCESS','REVOKED'))
        self.assertEqual((request['task_id'],request['attempt_id']),('demo-b','attempt-b'))
        self.assertEqual((request['state'],request['attempts'],provider.calls,terminal,releases),('SUCCEEDED',1,1,1,1))
        self.assertEqual(hashlib.sha256(request.pop('result_json').encode()).hexdigest(),artifact)
        trace.append('INDEPENDENT_SQLITE_READBACK')
        print('SAME_TASK_TRACE '+json.dumps(dict(original_task_reference=ORIGINAL,
            isolated_task=task,request=request,candidate=candidate,artifact_sha256=artifact,
            trace=trace,contract_field_matches=matches,intake_plans='NOT_APPLICABLE_EXISTING_REGISTERED_TASK',
            provider_calls=provider.calls,terminal_events=terminal,releases=releases,
            real_agent=False,formal_identity=False,formal_acceptance=False),sort_keys=True))

if __name__=='__main__':unittest.main()
