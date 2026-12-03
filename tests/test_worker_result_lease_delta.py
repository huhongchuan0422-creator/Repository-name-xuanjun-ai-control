"""New fixed-runtime result-commit regression only; fresh synthetic DB/provider.
No old HOLD/DB/resume, listener, real model or network.
"""
import json,os,pathlib,shutil,subprocess,sys,tempfile,time,unittest
P=pathlib.Path;R=P(__file__).resolve().parents[1]
D=R.parents[1]/'tc-dispatch-assembly-20261203/lease-result-regression-20261204-0437'

def probe(root,mode):
    root=P(root);sys.path[:0]=[str(root/'scripts'),str(root/'tests')]
    from unittest.mock import patch
    import test_registered_dispatch as original
    from task_center_mcp_service import MCPWorkerAdmission
    f=original.RegisteredDispatchTests();f.prepare_only(root/'fresh-fixture')
    c=f.fixture;clock=[time.time()];c.control.clock=lambda:clock[0]
    lease=clock[0]+(1 if mode=='late_expiry' else 60)
    c.executor.start('demo-b','attempt-b',['fake:demo-b'],lease)
    f.mcp.assign(f.identity);queued=f.mcp.dispatch(f.dispatch)
    request=queued['request_id'];audit_before={tuple(r) for r in c.control.db.execute('SELECT rowid,* FROM model_audit')}
    calls=[]
    class Provider:
        def invoke(self,*a,**k):
            calls.append('synthetic_call')
            if mode=='late_expiry':clock[0]+=2
            elif mode=='epoch_changed':
                c.control.db.execute("UPDATE tasks SET epoch=epoch+1 WHERE task_id='demo-b'");c.control.db.commit();clock[0]+=.1
            elif mode=='permission_revoked':
                f.host_config['bindings'].clear();clock[0]+=.1
            else:clock[0]+=.1
            return dict(content='synthetic provider returned once',usage=dict(input_tokens=1,output_tokens=1,total_tokens=2),provider_request_id='offline-fixture')
    scheduler=original.ModelScheduler(c.control,adapters={'openai-compatible':Provider()},clock=lambda:clock[0],admission=MCPWorkerAdmission(f.role_contract,f.host_config))
    def forbid(*a,**k):raise AssertionError('NETWORK_OR_LISTENER_FORBIDDEN')
    try:
        with patch('socket.socket',side_effect=forbid),patch('socket.create_connection',side_effect=forbid),patch('socket.getaddrinfo',side_effect=forbid):
            result=scheduler.run_once()
        row=c.control.db.execute('SELECT state,attempts,result_json,error_kind,updated_at FROM model_requests WHERE request_id=?',(request,)).fetchone()
        attempts=c.control.db.execute('SELECT count(*) FROM model_call_attempts WHERE request_id=?',(request,)).fetchone()[0]
        usage=c.control.db.execute('SELECT count(*) FROM model_usage_attempts WHERE request_id=?',(request,)).fetchone()[0]
        audits={tuple(r) for r in c.control.db.execute('SELECT rowid,* FROM model_audit')}
        reservations=c.control.db.execute('SELECT state FROM model_call_reservations WHERE request_id=?',(request,)).fetchall()
        print(json.dumps(dict(mode=mode,worker_result=result,request_state=row['state'],attempts=row['attempts'],result_written=row['result_json'] is not None,provider_calls=len(calls),call_records=attempts,usage_records=usage,old_audit_preserved=audit_before<=audits,result_timestamp_is_return_time=row['updated_at']==clock[0],reservation_states=[r[0] for r in reservations],lease_valid_at_return=clock[0]<lease,resume_called=False,network=0)))
    finally:f.close_prepared()

class ResultLeaseDelta(unittest.TestCase):
    def run_mode(self,mode):
        D.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=D) as td:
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
            (D/(mode+'-'+suffix+'.stderr.log')).write_text(p.stderr)
            self.assertEqual(p.returncode,0,p.stderr)
            value=json.loads(p.stdout);(D/(mode+'-'+suffix+'.json')).write_text(json.dumps(value,indent=2))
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

if __name__=='__main__':
    if len(sys.argv)==4 and sys.argv[1]=='--probe':probe(sys.argv[2],sys.argv[3])
    else:unittest.main()
