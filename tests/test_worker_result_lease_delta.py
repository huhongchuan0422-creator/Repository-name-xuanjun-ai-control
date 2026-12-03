"""New fixed-runtime result-commit regression only; fresh synthetic DB/provider.
No old HOLD/DB/resume, listener, real model or network.
"""
import hashlib,json,os,pathlib,shutil,subprocess,sys,tempfile,time,unittest
P=pathlib.Path;R=P(__file__).resolve().parents[1]
D=R.parents[1]/'tc-dispatch-assembly-20261203/lease-result-regression-20261204-0437'

def probe(root,mode):
    root=P(root);sys.path[:0]=[str(root/'scripts'),str(root/'tests')]
    from unittest.mock import patch
    import test_registered_dispatch as original
    from task_center_mcp_service import MCPWorkerAdmission
    import model_orchestration as model
    f=original.RegisteredDispatchTests();f.prepare_only(root/'fresh-fixture')
    c=f.fixture;P(c.db).chmod(0o600)
    clock=[time.time()];c.control.clock=lambda:clock[0]
    lease=clock[0]+(1 if mode=='late_expiry' else 60)
    c.executor.start('demo-b','attempt-b',['fake:demo-b'],lease)
    f.mcp.assign(f.identity);queued=f.mcp.dispatch(f.dispatch)
    request=queued['request_id'];audit_before={tuple(r) for r in c.control.db.execute('SELECT rowid,* FROM model_audit')}
    calls=[];provider_evidence={}
    original_control=c.control;original_master=c.control.master_key
    class Provider:
        def invoke(self,*a,**k):
            calls.append('synthetic_call')
            if mode=='late_expiry':clock[0]+=2
            elif mode=='epoch_changed':
                c.control.db.execute("UPDATE tasks SET epoch=epoch+1 WHERE task_id='demo-b'");c.control.db.commit();clock[0]+=.1
            elif mode=='permission_revoked':
                f.host_config['bindings'].clear();clock[0]+=.1
            else:clock[0]+=.1
            if mode=='query_unknown':
                raise model.ProviderError('TIMEOUT_UNKNOWN','synthetic status unconfirmed',False)
            returned=dict(content='synthetic provider returned once',usage=dict(input_tokens=1,output_tokens=1,total_tokens=2),provider_request_id='offline-fixture')
            if mode=='query_known':
                # Fresh UNKNOWN comes from the original timeout path, not SQL
                # rewriting a successful or historical request. Only this call's
                # known provider result is retained in the live fixture closure.
                provider_evidence[request]=returned
                raise model.ProviderError('TIMEOUT_UNKNOWN','synthetic transport timeout',False)
            return returned
    scheduler=original.ModelScheduler(c.control,adapters={'openai-compatible':Provider()},clock=lambda:clock[0],admission=MCPWorkerAdmission(f.role_contract,f.host_config))
    def forbid(*a,**k):raise AssertionError('NETWORK_OR_LISTENER_FORBIDDEN')
    try:
        with patch('socket.socket',side_effect=forbid),patch('socket.create_connection',side_effect=forbid),patch('socket.getaddrinfo',side_effect=forbid):
            result=scheduler.run_once()
            query_trace=None
            if mode in ('query_known','query_unknown'):
                before_query=c.control.db.execute('SELECT state FROM model_requests WHERE request_id=?',(request,)).fetchone()[0]
                assert before_query=='UNKNOWN'
                before_executions=len(calls);query_calls=[]
                original_query=c.control.query_provider_reconciliation
                def observe_query(request_id,kind,adapter,now=None):
                    original_adapter_query=adapter.query_request
                    def observe_binding(binding):
                        assert binding['request_id']==request and binding['task_id']=='demo-b'
                        assert binding['attempt_id']=='attempt-b'
                        query_calls.append('original_status_query')
                        return original_adapter_query(binding)
                    with patch.object(adapter,'query_request',side_effect=observe_binding):
                        return original_query(request_id,kind,adapter,now=now)
                clock[0]+=1
                receipt=None;outcome=None;query_error=None
                with patch.object(c.control,'query_provider_reconciliation',side_effect=observe_query), patch.object(model,'issue_provider_reconciliation_receipt',wraps=model.issue_provider_reconciliation_receipt) as issuer:
                    try:
                        receipt=c.provider_receipt(request,'PROVIDER_RESULT_QUERY',clock[0],provider_evidence.get(request))
                    except ValueError as error:
                        assert mode=='query_unknown' and str(error)=='RESULT_QUERY_RESULT_REQUIRED'
                        query_error=str(error)
                    receipts_issued=issuer.call_count
                    if receipt is not None:
                        clock[0]+=.1
                        outcome=c.control.reconcile_request(request,receipt,now=clock[0],
                            expected_task_id='demo-b',expected_attempt_id='attempt-b',expected_project_id='demo-project')
                    canonical_verifications=issuer.call_count-receipts_issued
                after_query=c.control.db.execute('SELECT state FROM model_requests WHERE request_id=?',(request,)).fetchone()[0]
                actions=[r[0] for r in c.control.db.execute('SELECT action FROM model_audit WHERE target_id=? ORDER BY rowid',(request,))]
                reconciliation=[dict(r) for r in c.control.db.execute('SELECT attempt_number,outcome FROM model_request_reconciliations WHERE request_id=?',(request,))]
                query_trace=dict(stage='QUERY_AND_RECONCILE_BEFORE_FIXTURE_CLOSE',
                    same_live_control_and_master=c.control is original_control and c.control.master_key is original_master,
                    original_adapter_ref='ModelOrchestrationTests.provider_receipt.ProviderQuery',
                    query_kind='PROVIDER_RESULT_QUERY',query_calls=len(query_calls),
                    provider_result_known=request in provider_evidence,
                    provider_result_evidence_ref=('sha256:'+hashlib.sha256(model.canonical(provider_evidence[request]).encode()).hexdigest()) if request in provider_evidence else None,
                    receipt_ref=('sha256:'+hashlib.sha256(receipt.encode()).hexdigest()) if receipt is not None else None,
                    receipt_issued=receipts_issued,receipt_canonical_verifications=canonical_verifications,query_error=query_error,
                    executor_additional_calls=len(calls)-before_executions,
                    observed_states=[queued['state'],before_query,after_query],
                    reconciliation=outcome,audit_actions=actions,reconciliation_rows=reconciliation,
                    secret_material_exported=False,fixture_closed_before_query=False)
        row=c.control.db.execute('SELECT state,attempts,result_json,error_kind,updated_at FROM model_requests WHERE request_id=?',(request,)).fetchone()
        attempts=c.control.db.execute('SELECT count(*) FROM model_call_attempts WHERE request_id=?',(request,)).fetchone()[0]
        usage=c.control.db.execute('SELECT count(*) FROM model_usage_attempts WHERE request_id=?',(request,)).fetchone()[0]
        audits={tuple(r) for r in c.control.db.execute('SELECT rowid,* FROM model_audit')}
        reservations=c.control.db.execute('SELECT state FROM model_call_reservations WHERE request_id=?',(request,)).fetchall()
        print(json.dumps(dict(mode=mode,worker_result=result,request_state=row['state'],attempts=row['attempts'],result_written=row['result_json'] is not None,provider_calls=len(calls),call_records=attempts,usage_records=usage,old_audit_preserved=audit_before<=audits,query_trace=query_trace,result_timestamp_is_return_time=row['updated_at']==clock[0],reservation_states=[r[0] for r in reservations],lease_valid_at_return=clock[0]<lease,resume_called=False,network=0)))
    finally:f.close_prepared()

class ResultLeaseDelta(unittest.TestCase):
    def run_mode(self,mode):
        D.mkdir(exist_ok=True)
        evidence_dir=D/'query-lifecycle-0642' if mode.startswith('query_') else D
        evidence_dir.mkdir(mode=0o700,exist_ok=True)
        with tempfile.TemporaryDirectory(dir=evidence_dir) as td:
            root=P(td)
            shutil.copytree(R/'scripts',root/'scripts',ignore=shutil.ignore_patterns('__pycache__','*.pyc'))
            (root/'tests').mkdir()
            for name in ('test_registered_dispatch.py','test_model_orchestration.py'):shutil.copy2(R/'tests'/name,root/'tests'/name)
            for source in (D/'fixed-source').glob('*.py'):shutil.copy2(source,root/'scripts'/source.name)
            if os.environ.get('TC_LEASE_REPRO_BASE')!='1':
                shutil.copy2(R/'deploy/tc-worker-result-lease-20261204/scripts/model_orchestration.py',root/'scripts/model_orchestration.py')
            env=dict(os.environ,PYTHONDONTWRITEBYTECODE='1',PYTHONPATH=os.pathsep.join((str(R/'producer-test-assets/deps'),str(root/'scripts'),str(root/'tests'))))
            p=subprocess.run([sys.executable,'-B',str(P(__file__).resolve()),'--probe',str(root),mode],env=env,cwd=root,capture_output=True,text=True,timeout=20)
            suffix='base' if os.environ.get('TC_LEASE_REPRO_BASE')=='1' else 'result'
            log=evidence_dir/(mode+'-'+suffix+'.stderr.log');log.write_text(p.stderr);log.chmod(0o600)
            self.assertEqual(p.returncode,0,p.stderr)
            value=json.loads(p.stdout)
            report=evidence_dir/(mode+'-'+suffix+'.json');report.write_text(json.dumps(value,indent=2));report.chmod(0o600)
            self.assertEqual(value['provider_calls'],1);self.assertEqual(value['call_records'],1)
            self.assertTrue(value['old_audit_preserved'])
            return value
    def test_late_expiry_rejects_success_without_repeating_or_erasing_call(self):
        value=self.run_mode('late_expiry')
        self.assertFalse(value['result_written'],value)
        self.assertEqual(value['worker_result']['state'],'UNKNOWN',value)
        self.assertEqual(value['worker_result']['error'],'LATE_WORKER_RESULT_REJECTED')
        self.assertEqual(value['request_state'],'RUNNING')
        self.assertEqual(value['usage_records'],0)
        self.assertEqual(value['reservation_states'],['ACTIVE'])
    def test_authorization_epoch_change_during_call_rejects_result(self):
        value=self.run_mode('epoch_changed');self.assertFalse(value['result_written'],value)
        self.assertEqual(value['worker_result']['state'],'UNKNOWN');self.assertEqual(value['usage_records'],0)
    def test_permission_revoked_during_call_uses_original_admission_contract(self):
        value=self.run_mode('permission_revoked');self.assertFalse(value['result_written'],value)
        self.assertEqual(value['worker_result']['state'],'UNKNOWN')
    def test_same_current_lease_and_generation_accepts_one_return(self):
        value=self.run_mode('valid_return');self.assertTrue(value['result_written'],value)
        self.assertEqual(value['worker_result']['state'],'SUCCEEDED');self.assertEqual(value['usage_records'],1)
        self.assertTrue(value['result_timestamp_is_return_time'])

class ProviderQueryLifecycleDelta(unittest.TestCase):
    # Reuse the original fresh-runtime fixture runner, not another generator.
    run_mode=ResultLeaseDelta.run_mode
    def test_known_original_provider_result_queries_before_fixture_close(self):
        value=self.run_mode('query_known');query=value['query_trace']
        self.assertTrue(query['same_live_control_and_master'])
        self.assertEqual(query['query_calls'],1);self.assertEqual(query['executor_additional_calls'],0)
        self.assertEqual(query['observed_states'],['QUEUED','UNKNOWN','SUCCEEDED'])
        self.assertEqual(query['receipt_issued'],1);self.assertTrue(query['provider_result_known'])
        self.assertEqual(query['receipt_canonical_verifications'],1)
        self.assertEqual(query['reconciliation']['outcome'],'RESULT_RECOVERED')
        self.assertEqual(query['reconciliation_rows'],[{'attempt_number':1,'outcome':'RESULT_RECOVERED'}])
        self.assertIn('PROVIDER_RECONCILIATION_QUERY',query['audit_actions'])
        self.assertIn('REQUEST_RECONCILE',query['audit_actions'])
        self.assertEqual(value['attempts'],1);self.assertTrue(value['result_written'])
        self.assertFalse(query['secret_material_exported'])
    def test_unconfirmed_result_remains_unknown_without_receipt_or_reexecution(self):
        value=self.run_mode('query_unknown');query=value['query_trace']
        self.assertTrue(query['same_live_control_and_master'])
        self.assertEqual(query['query_calls'],1);self.assertEqual(query['executor_additional_calls'],0)
        self.assertEqual(query['observed_states'],['QUEUED','UNKNOWN','UNKNOWN'])
        self.assertEqual(query['receipt_issued'],0);self.assertIsNone(query['receipt_ref'])
        self.assertEqual(query['query_error'],'RESULT_QUERY_RESULT_REQUIRED')
        self.assertEqual(query['reconciliation_rows'],[]);self.assertFalse(value['result_written'])
        self.assertNotIn('REQUEST_RECONCILE',query['audit_actions'])


if __name__=='__main__':
    if len(sys.argv)==4 and sys.argv[1]=='--probe':probe(sys.argv[2],sys.argv[3])
    else:unittest.main()
