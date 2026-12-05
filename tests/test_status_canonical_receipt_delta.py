"""New bounded receipt projection only. Real handler/host/SQL, synthetic authority IO."""
import contextlib,copy,http.client,importlib.util,io,json,sqlite3,sys,unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
R=Path(__file__).resolve().parents[1];C=R/'deploy/tc-mcp-rejection-diagnostics-20261205'
sys.path[:0]=[str(C/'scripts'),str(R/'scripts'),str(R/'producer-test-assets/deps')]
def load(name,path):
    s=importlib.util.spec_from_file_location(name,path);m=importlib.util.module_from_spec(s);s.loader.exec_module(m);return m
app=load('status_diag_app',C/'scripts/task_center_app.py');dev=load('status_actual_dev',C/'scripts/task_center_mcp_development.py')
rb_spec=importlib.util.spec_from_file_location('task_center_development_receipt_readback',R/'scripts/task_center_development_receipt_readback.py')
rb=importlib.util.module_from_spec(rb_spec);sys.modules['task_center_development_receipt_readback']=rb;rb_spec.loader.exec_module(rb)
from native_development_executor import NativeDevelopmentExecutor,digest,_execution_request,execution_event
from native_sandbox_runner import BubblewrapNativeRunner
from task_supervisor import canonical,Supervisor
SECRET='SYNTHETIC_NEVER_EXPORT_314159'
class StatusReceiptDelta(unittest.TestCase):
    def setUp(self):
        self.db=sqlite3.connect(':memory:');self.db.row_factory=sqlite3.Row;self.addCleanup(self.db.close)
        self.db.execute(next(sql for sql in Supervisor._v3_schema_statements() if sql.startswith('CREATE TABLE IF NOT EXISTS events(')))
        self.db.executescript("""CREATE TABLE role_templates(tenant_id TEXT,role_id TEXT,version TEXT,phase TEXT,review_kind TEXT,enabled INT,writer_allowed INT);
          CREATE TABLE model_assignments(tenant_id TEXT,task_id TEXT,attempt_id TEXT,role_id TEXT,principal_id TEXT,role_version TEXT,state TEXT);""")
        self.plan='a'*64;self.contract={'developer':{'issuer':'fixture','subject':'developer'},'trusted_reviewers':[{'issuer':'fixture','subject':'qa','role':'QA'},{'issuer':'fixture','subject':'security','role':'SECURITY'}]}
        self.task=dict(task_id='task-a',attempt_id='attempt-a',spec_sha256='b'*64,checkpoint_sha256='c'*64,state='RUNNING',authority_state='VALID')
        self.candidate=dict(schema=1,task_id='task-a',attempt_id='attempt-a',lease_id='not-public-'+SECRET,fence=1,epoch=1,target_repository='private/'+SECRET,code_commit='d'*40,files={'private/'+SECRET:'e'*64},execution_required=True)
        self.cid=digest(self.candidate);self.eid=execution_event(self.candidate)
        self.detail=dict(exit_code=0,stdout_sha256='1'*64,stderr_sha256='2'*64,host_checks=[True]*10,boundaries_enforced=True,pure_contract_audited=True)
        self.receipt=dict(schema=1,execution_id=self.cid,candidate_sha256=self.cid,code_commit='d'*40,test_plan_sha256=self.plan,state='PASSED',isolation='ISOLATED',tests_executed=10,result_sha256=digest(self.detail))
        self.event('candidate','DEVELOPMENT_CANDIDATE',self.candidate)
        self.event(self.eid,'DEVELOPMENT_EXECUTION',dict(candidate_sha256=self.cid,receipt=self.receipt,private_identity=SECRET))
        self.event(self.eid+':sandbox-result','SANDBOX_RESULT',dict(state='PASSED',receipt=self.receipt,detail=self.detail,raw_stderr=SECRET))
        intent=_execution_request(self.candidate,self.plan)
        self.event(self.eid+':intent','DEVELOPMENT_EXECUTION_INTENT',intent)
        self.event(self.eid+':sandbox-intent','SANDBOX_INTENT',dict(request_sha256=digest(intent),test_plan_sha256=self.plan))
        rows=[]
        for role,phase,kind in (('qa','REVIEWER','QA'),('security','REVIEWER','SECURITY'),('acceptor','ACCEPTOR',None)):
            self.db.execute('INSERT INTO role_templates VALUES(?,?,?,?,?,?,?)',('tenant-a',role,'v1',phase,kind,1,0))
            self.db.execute('INSERT INTO model_assignments VALUES(?,?,?,?,?,?,?)',('tenant-a','task-a','attempt-a',role,role,'v1','ASSIGNED'))
            rows.append(dict(tenant_id='tenant-a',principal_id=role,project_id='project-a',task_id='task-a',spec_sha256='b'*64,checkpoint_sha256='c'*64,contract_sha256=digest(self.contract),role_id=role,role_version='v1',phase=phase,review_kind=kind,authority_identity={'issuer':'fixture','subject':role},actions=['task_development_status'],candidate_root=None,executor_profile=None))
        def forbidden(*a,**k):raise AssertionError('NO_RUNNER_OR_BUSINESS_EXECUTION')
        self.host=dev.DevelopmentHost(rows,native_executor=NativeDevelopmentExecutor(SimpleNamespace(execute=forbidden,lookup=forbidden),self.plan))
        self.identity=dict(tenant_id='tenant-a',principal_id='acceptor',project_id='project-a',scopes=['task:read'])
        self.service=SimpleNamespace(**{k:self.identity[k] for k in ('tenant_id','principal_id','project_id')},master_key=b'not-a-real-key',write_admission=forbidden)
        supervisor=SimpleNamespace(db=self.db,_task=lambda t:self.task,development_contract=lambda t:self.contract,close=lambda:None)
        def scope(context,task):
            if context['tenant_id']!='tenant-a' or task!='task-a':raise ValueError('PROJECT_TASK_NOT_VISIBLE')
        gateway=SimpleNamespace(tenants=SimpleNamespace(issue=lambda tenant,principal:dict(tenant_id=tenant,principal_id=principal)),assert_task_context=scope)
        self.service._open=lambda:(supervisor,gateway,None,None)
        self.model=lambda g,context,key:SimpleNamespace(context=context,tenant_id='tenant-a',_assert_expected_project=lambda task,project:None)
        self.auth=SimpleNamespace(authenticate=lambda *a:self.identity,bind_write_admission=lambda *a:None)
        self.handler=app.build_handler('/NEVER_OPEN_DB',b'not-a-real-key','tenant-a','fixture',model_master_key=b'synthetic',external_origin='https://status.example.invalid',mcp_auth_store=self.auth,mcp_development_host=self.host)
        self.db.commit();self.db.execute('PRAGMA query_only=ON');self.trace=[];self.db.set_trace_callback(self.trace.append)
    def event(self,eid,kind,value):
        self.db.execute('INSERT INTO events VALUES(?,?,?,?,?,?,?,?)',('task-a','attempt-a',eid,kind,1,'SYNTHETIC_EXISTING_EVIDENCE',digest(value),canonical(value)))
    def change(self,eid,modify):
        self.db.execute('PRAGMA query_only=OFF');row=self.db.execute('SELECT payload_json FROM events WHERE event_id=?',(eid,)).fetchone();value=json.loads(row[0]);modify(value)
        self.db.execute('UPDATE events SET payload_json=?,evidence_ref=? WHERE event_id=?',(canonical(value),digest(value),eid));self.db.commit();self.db.execute('PRAGMA query_only=ON');self.trace.clear()
    def request(self,args=None):
        value={'jsonrpc':'2.0','id':1,'method':'tools/call','params':{'name':'task_development_status','arguments':args or {'task_id':'task-a','attempt_id':'attempt-a'}}};raw=json.dumps(value).encode();nl=chr(13)+chr(10)
        request=('POST /mcp HTTP/1.1'+nl+'Host: status.example.invalid'+nl+'Authorization: Bearer '+SECRET+nl+'Content-Length: '+str(len(raw))+nl+nl).encode()+raw
        h=self.handler.__new__(self.handler);h.rfile=io.BytesIO(request);h.wfile=io.BytesIO();h.connection=SimpleNamespace(gettimeout=lambda:None,settimeout=lambda n:None);h.client_address=('127.0.0.1',0);h.server=SimpleNamespace();h.close_connection=True
        logs=io.StringIO();before=self.db.total_changes;self.trace.clear()
        def dispatch(service,identity,config,value,*a,**k):return self.host.rpc(service,identity,value)
        with patch.object(app,'MCPTaskService',return_value=self.service),patch.object(app,'dispatch_rpc',side_effect=dispatch),patch.object(dev,'ModelControl',side_effect=self.model),patch.object(BubblewrapNativeRunner,'__init__',side_effect=AssertionError('RUNNER_FORBIDDEN')),patch('socket.socket',side_effect=AssertionError('NETWORK_FORBIDDEN')),contextlib.redirect_stderr(logs):h.handle_one_request()
        response=http.client.HTTPResponse(SimpleNamespace(makefile=lambda *a,**k:io.BytesIO(h.wfile.getvalue())));response.begin();body=response.read();self.assertNotIn(SECRET,body.decode()+logs.getvalue())
        self.assertEqual(before,self.db.total_changes)
        self.assertTrue(all(sql.lstrip().upper().startswith('SELECT') for sql in self.trace),self.trace)
        data=json.loads(body)
        return response.status,json.loads(data['result']['content'][0]['text']) if response.status==200 else data
    def test_bound_three_roles_read_exact_whitelist_and_original_summary_select_only(self):
        for role in ('qa','security','acceptor'):
            self.identity['principal_id']=role;self.service.principal_id=role
            status,value=self.request();self.assertEqual(status,200);self.assertEqual(value['canonical_task_state'],'RUNNING');self.assertEqual(value['authority_state'],'VALID');self.assertTrue(value['observation_only'])
            evidence=value['canonical_execution_evidence'];self.assertEqual(evidence['read_state'],'AVAILABLE')
            self.assertEqual(set(evidence['receipt']),set(rb.RECEIPT_FIELDS));self.assertEqual(set(evidence['detail']),set(rb.DETAIL_FIELDS));self.assertEqual(len(evidence['case_index_order']),10);self.assertEqual(evidence['detail']['host_checks'],[True]*10)
    def test_wrong_task_attempt_principal_and_event_selector_do_not_disclose(self):
        for args in ({'task_id':'other-task','attempt_id':'attempt-a'},{'task_id':'task-a','attempt_id':'other-attempt'},{'task_id':'task-a','attempt_id':'attempt-a','event_id':SECRET}):
            self.assertEqual(self.request(args)[0],400)
        self.identity['principal_id']='unbound';self.service.principal_id='unbound';self.assertEqual(self.request()[0],400)
    def test_dual_receipt_event_hash_plan_and_result_hash_mismatch_are_nonblocking(self):
        cases=[(self.eid+':sandbox-result',lambda v:v['receipt'].update(code_commit='f'*40),'CANONICAL_DUAL_RECEIPT_MISMATCH'),
               (self.eid+':sandbox-intent',lambda v:v.update(test_plan_sha256='f'*64),'CANONICAL_INTENT_PLAN_MISMATCH'),
               (self.eid+':sandbox-result',lambda v:v['detail'].update(stdout_sha256='3'*64),'CANONICAL_RESULT_HASH_MISMATCH')]
        original=list(self.db.iterdump())
        for eid,mutate,code in cases:
            self.change(eid,mutate);status,value=self.request();self.assertEqual(status,200);self.assertEqual(value['canonical_execution_evidence']['code'],code)
            self.db.execute('PRAGMA query_only=OFF');self.db.executescript('DROP TABLE events;DROP TABLE role_templates;DROP TABLE model_assignments;'+chr(10).join(original));self.db.execute('PRAGMA query_only=ON')
        self.db.execute('PRAGMA query_only=OFF');self.db.execute('UPDATE events SET evidence_ref=? WHERE event_id=?',('0'*64,self.eid));self.db.commit();self.db.execute('PRAGMA query_only=ON')
        self.assertEqual(self.request()[1]['canonical_execution_evidence']['code'],'CANONICAL_EVENT_HASH_MISMATCH')
    def test_missing_and_foreign_generation_evidence_keeps_original_status(self):
        self.db.execute('PRAGMA query_only=OFF');self.db.execute('UPDATE events SET attempt_id=? WHERE event_id=?',('another-attempt',self.eid+':sandbox-result'));self.db.commit();self.db.execute('PRAGMA query_only=ON')
        status,value=self.request();self.assertEqual(status,200);self.assertEqual(value['canonical_execution_evidence']['code'],'CANONICAL_RECEIPT_NOT_AVAILABLE')
    def test_extra_sensitive_detail_is_not_exposed_or_claimed_verifiable(self):
        detail=dict(self.detail,raw_stdout=SECRET,env={'key':SECRET});receipt=dict(self.receipt,result_sha256=digest(detail))
        self.change(self.eid,lambda v:v.update(receipt=receipt));self.change(self.eid+':sandbox-result',lambda v:v.update(receipt=receipt,detail=detail))
        status,value=self.request();self.assertEqual(status,200);self.assertEqual(value['canonical_execution_evidence']['code'],'CANONICAL_RECEIPT_SCHEMA_MISMATCH')
    def test_actual_false_check_retained_not_rewritten_as_pass(self):
        detail=copy.deepcopy(self.detail);detail['exit_code']=1;detail['host_checks'][3]=False
        receipt=dict(self.receipt,state='FAILED',result_sha256=digest(detail))
        self.change(self.eid,lambda v:v.update(receipt=receipt));self.change(self.eid+':sandbox-result',lambda v:v.update(state='FAILED',receipt=receipt,detail=detail))
        status,value=self.request();self.assertEqual(status,200);e=value['canonical_execution_evidence'];self.assertEqual(e['read_state'],'AVAILABLE');self.assertFalse(e['detail']['host_checks'][3]);self.assertEqual(e['receipt']['state'],'FAILED')

if __name__=='__main__':
    output=io.StringIO();result=unittest.TextTestRunner(stream=output,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(StatusReceiptDelta))
    D=R.parents[1]/'tc-role-oauth-fix-20261205/acceptor-diagnostic-1245';D.mkdir(exist_ok=True);(D/'status-receipt-result.log').write_text(output.getvalue());print(output.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
