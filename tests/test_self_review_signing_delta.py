"""Only newly authorized self-sign seam; synthetic custody, no real auth/network/keys."""
import copy,importlib.util,json,sys,unittest,io,types
from pathlib import Path
from unittest.mock import patch
R=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(R/'tests'),str(R/'scripts'),str(R/'producer-test-assets/deps')]
import test_review_schema_event_refs_delta as fx
from task_supervisor import Supervisor
from model_orchestration import ModelControl
from native_development_executor import require_execution
import entry_review_gate as gate
C=R/'deploy/tc-self-review-signing-20261205/scripts'
def load(name,path):
 s=importlib.util.spec_from_file_location(name,path);m=importlib.util.module_from_spec(s);s.loader.exec_module(m);return m
dev=load('self_sign_dev',C/'task_center_mcp_development.py')
# Dispatcher imports ACTIONS once at runtime, as the installed process does.
with patch.dict(sys.modules,{'task_center_mcp_development':dev}):dispatch=load('self_sign_dispatch',C/'task_center_mcp_dispatch_host.py')
class SelfSigningDelta(unittest.TestCase):
 def setUp(self):
  old=fx.ReviewSchemaEventRefsDelta('runTest');old.setUp();self.addCleanup(old.doCleanups);self.old=old;f=self.f=old.f
  f.db.execute('PRAGMA query_only=OFF');f.db.execute('CREATE TABLE model_audit(audit_id TEXT,tenant_id TEXT,principal TEXT,action TEXT,target TEXT,detail_json TEXT,observed_at REAL)');f.db.commit()
  self.keys={'QA-KEY':b'Q'*32,'SEC-KEY':b'S'*32};self.key_requests=[]
  def keys(task,ids):self.key_requests.append((task,ids));return {k:self.keys[k] for k in ids}
  rows=copy.deepcopy(f.host.bindings)
  for b in rows:
   if b['phase']=='REVIEWER':b['actions'].append('task_development_sign_review')
  self.host=dev.DevelopmentHost(rows,review_keys_provider=keys,native_executor=f.host.native_executor)
  self.s=f.service._open()[0];self.s.clock=lambda:123.0
  self.s.development_candidate=types.MethodType(Supervisor.development_candidate,self.s)
  self.s._require_development_execution_ready=lambda cand,plan:require_execution(self.s,cand,plan)
  # Retain original pure gate and inject canonical write receiver only.
  self.writes=[]
  self.s.record_development_review=lambda *a,**kw:self.writes.append((a,kw)) or {'state':'RECORDED'}
  base=f.model
  def model(*a):
   c=base(*a);c.db=f.db;c._audit=types.MethodType(ModelControl._audit,c);return c
  self.model=model;f.service.write_admission=lambda:None
  self.config=dispatch.validate_config(None)
 def call(self,role='qa',args=None,name='task_development_sign_review'):
  f=self.f;f.identity.update(principal_id=role,scopes=['task:read','task:submit']);f.service.principal_id=role
  args=args or dict(task_id='task-a',attempt_id='attempt-a',candidate_event_id='candidate-source-existing',bundle_sha256=self.old.bundle,decision='PASS')
  request={'jsonrpc':'2.0','id':1,'method':'tools/call','params':{'name':name,'arguments':args}}
  with patch.object(dev,'ModelControl',side_effect=self.model),patch.object(dev,'_controlled_candidate_files',return_value=self.old.files):
   response=dispatch.dispatch_rpc(f.service,f.identity,self.config,request,False,development_host=self.host)
  return json.loads(response['result']['content'][0]['text'])
 def test_http_handler_binds_write_auth_and_returns_only_own_signed_envelope(self):
  import contextlib,http.client
  from types import SimpleNamespace
  f=self.f;app=fx.fx.app;f.identity.update(principal_id='qa',scopes=['task:read','task:submit']);f.service.principal_id='qa'
  bound=[];f.auth.bind_write_admission=lambda *a:bound.append(True) or (lambda:None)
  handler=app.build_handler('/NEVER_OPEN_DB',b'synthetic','tenant-a','fixture',model_master_key=b'synthetic',external_origin='https://status.example.invalid',mcp_auth_store=f.auth,mcp_development_host=self.host)
  args=dict(task_id='task-a',attempt_id='attempt-a',candidate_event_id='candidate-source-existing',bundle_sha256=self.old.bundle,decision='PASS')
  raw=json.dumps({'jsonrpc':'2.0','id':1,'method':'tools/call','params':{'name':'task_development_sign_review','arguments':args}}).encode();nl=chr(13)+chr(10)
  request=('POST /mcp HTTP/1.1'+nl+'Host: status.example.invalid'+nl+'Authorization: Bearer SYNTHETIC'+nl+'Content-Length: '+str(len(raw))+nl+nl).encode()+raw
  h=handler.__new__(handler);h.rfile=io.BytesIO(request);h.wfile=io.BytesIO();h.connection=SimpleNamespace(gettimeout=lambda:None,settimeout=lambda n:None);h.client_address=('127.0.0.1',0);h.server=SimpleNamespace();h.close_connection=True
  with patch.object(app,'WRITE_TOOLS',dispatch.WRITE_TOOLS),patch.object(app,'MCPTaskService',return_value=f.service),patch.object(app,'dispatch_rpc',side_effect=dispatch.dispatch_rpc),patch.object(dev,'ModelControl',side_effect=self.model),patch.object(dev,'_controlled_candidate_files',return_value=self.old.files),patch('socket.socket',side_effect=AssertionError('NETWORK_FORBIDDEN')),contextlib.redirect_stderr(io.StringIO()):h.handle_one_request()
  response=http.client.HTTPResponse(SimpleNamespace(makefile=lambda *a,**kw:io.BytesIO(h.wfile.getvalue())));response.begin();self.assertEqual(response.status,200)
  value=json.loads(json.loads(response.read())['result']['content'][0]['text'])
  self.assertEqual(value['review']['payload']['role'],'QA');self.assertEqual(bound,[True]);self.assertFalse(value['canonical_review_written']);self.assertFalse(value['release_approved'])
  self.assertNotIn('SEC-KEY',json.dumps(value));self.assertNotIn('Q'*32,json.dumps(value))
 def test_only_registered_reviewers_see_tool_and_cross_tenant_rejected(self):
  for role in ('qa','security','acceptor','developer'):
   identity=dict(tenant_id='tenant-a',principal_id=role,project_id='project-a')
   self.assertEqual('task_development_sign_review' in [t['name'] for t in self.host.visible(identity)],role in ('qa','security'))
  self.host.bindings[0]['tenant_id']='foreign-tenant'
  with self.assertRaises(ValueError):self.call()
  self.assertEqual(self.key_requests,[])
 def test_two_own_signatures_original_verifier_and_consumer_closed_loop(self):
  records=[self.call(role)['review'] for role in ('qa','security')]
  self.assertEqual(self.key_requests,[('task-a',('QA-KEY',)),('task-a',('SEC-KEY',))])
  self.assertEqual([r['payload']['role'] for r in records],['QA','SECURITY'])
  for record in records:self.assertEqual(gate.authenticated(record,self.keys),record['payload'])
  result=self.call('qa',dict(task_id='task-a',attempt_id='attempt-a',candidate_event_id='candidate-source-existing',reviewed_event_id='synthetic-review-id',reviews=records),'task_development_review')
  self.assertEqual(result['state'],'ISOLATED_TEST_ELIGIBLE');self.assertEqual(len(self.writes),1)
  self.assertEqual(self.writes[0][0][3],self.old.bundle)
  audits=self.f.db.execute("SELECT principal,detail_json FROM model_audit WHERE action='AUTHENTICATED_SELF_DEVELOPMENT_REVIEW'").fetchall()
  self.assertEqual({r[0] for r in audits},{'qa','security'})
  for _,raw in audits:
   value=json.loads(raw);self.assertIn(value['record_id'],[r['record_id'] for r in records]);self.assertNotIn('signature',raw);self.assertNotIn('key_id',raw)
  self.assertIn('task_development_sign_review',dispatch.WRITE_TOOLS)
 def test_wrong_identity_scope_role_and_caller_payload_cannot_sign(self):
  for role in ('developer','acceptor','unbound'):
   with self.assertRaises(ValueError):self.call(role)
  base=dict(task_id='task-a',attempt_id='attempt-a',candidate_event_id='candidate-source-existing',bundle_sha256=self.old.bundle,decision='PASS')
  for change in ({'reviewer':'security'},{'key_id':'SEC-KEY'},{'payload':{}},{'attempt_id':'wrong'},{'task_id':'other'},{'candidate_event_id':'foreign'},{'bundle_sha256':'0'*64},{'decision':'FAIL'}):
   with self.assertRaises(ValueError):self.call(args=dict(base,**change))
  self.assertEqual(self.key_requests,[])
  self.f.identity.update(principal_id='qa',scopes=['task:read']);self.f.service.principal_id='qa'
  req={'jsonrpc':'2.0','method':'tools/call','params':{'name':'task_development_sign_review','arguments':base}}
  with self.assertRaisesRegex(ValueError,'DEVELOPMENT_OAUTH_SCOPE_REQUIRED'):self.host.rpc(self.f.service,self.f.identity,req)
 def test_assignment_changed_inside_transaction_prevents_signature(self):
  def revoke():
   # A committed revocation between initial check and BEGIN must be seen inside it.
   if not self.f.db.in_transaction:
    self.f.db.execute("UPDATE model_assignments SET state='REVOKED' WHERE principal_id='qa'");self.f.db.commit()
  self.f.service.write_admission=revoke
  with self.assertRaisesRegex(ValueError,'CURRENT_DEVELOPMENT_ROLE_REQUIRED'):self.call()
  self.assertFalse(self.f.db.in_transaction);self.assertEqual(self.key_requests,[])
 def test_changed_candidate_files_or_execution_no_signature(self):
  self.f.candidate['files']={'module.py':'0'*64};self.f.change('candidate-source-existing',lambda v:v.update(files=self.f.candidate['files']))
  self.f.db.execute('PRAGMA query_only=OFF')
  with self.assertRaises(ValueError):self.call()
  self.assertEqual(self.key_requests,[])
 def test_missing_protected_key_or_audit_failure_never_returns_signature(self):
  def denied(*a):raise PermissionError('SYNTHETIC_PROTECTED_REF_DENIED')
  self.host.review_keys_provider=denied
  with self.assertRaises(PermissionError):self.call()
  self.assertFalse(self.f.db.in_transaction)
  self.host.review_keys_provider=lambda *a:{'QA-KEY':b'bad'}
  with self.assertRaisesRegex(ValueError,'TRUSTED_AUTHORITY_KEY_UNAVAILABLE'):self.call()
  self.host.review_keys_provider=lambda task,ids:self.keys
  with patch.object(ModelControl,'_audit',side_effect=RuntimeError('SYNTHETIC_AUDIT_UNAVAILABLE')):
   with self.assertRaises(RuntimeError):self.call()
  self.assertFalse(self.f.db.in_transaction)
 def test_repeat_own_sign_is_deterministic_and_tamper_still_rejected(self):
  a=self.call()['review'];b=self.call()['review'];self.assertEqual(a,b)
  changed=copy.deepcopy(a);changed['payload']['reviewer']['subject']='security'
  with self.assertRaises(ValueError):gate.authenticated(changed,self.keys)
  self.assertEqual(self.writes,[])
if __name__=='__main__':
 out=io.StringIO();result=unittest.TextTestRunner(stream=out,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(SelfSigningDelta))
 D=R.parents[1]/'tc-role-review-support-20261205/self-signing-1449';D.mkdir(exist_ok=True);(D/'result.log').write_text(out.getvalue());print(out.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
