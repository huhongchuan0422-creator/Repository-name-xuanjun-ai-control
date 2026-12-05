"""Actual original handler, synthetic dependencies, no socket/DB/real OAuth calls."""
import contextlib,http.client,importlib.util,io,json,sys,unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
R=Path(__file__).resolve().parents[1];C=R/'deploy/tc-mcp-rejection-diagnostics-20261205'
sys.path[:0]=[str(R/'scripts'),str(R/'producer-test-assets/deps')]
spec=importlib.util.spec_from_file_location('diagnostic_app',C/'scripts/task_center_app.py');app=importlib.util.module_from_spec(spec);spec.loader.exec_module(app)
from task_center_mcp_development import DevelopmentHost
SECRET='SYNTHETIC_PRIVATE_DO_NOT_LOG_9d374'
class DiagnosticDelta(unittest.TestCase):
    def setUp(self):
        self.identity=dict(tenant_id='tenant-synthetic',principal_id='private-principal-'+SECRET,project_id='private-project-'+SECRET,scopes=['task:read'])
        self.auth=SimpleNamespace(authenticate=lambda *a:self.identity,bind_write_admission=lambda *a:None,
            register=lambda value:dict(client_id='synthetic'),exchange=lambda value:dict(exchanged=True))
        self.handler=app.build_handler('/not-opened-synthetic-db',b'NOT_REAL_KEY','tenant-synthetic','fixture',
            model_master_key=b'NOT_USED_SYNTHETIC',external_origin='https://diagnostic.example.invalid',mcp_auth_store=self.auth)
    def request(self,value=None,*,raw=None,path='/mcp',auth=True,dispatch=None,service_error=None,headers=None):
        if raw is None:raw=json.dumps(value if value is not None else {'jsonrpc':'2.0','id':1,'method':'tools/call','params':{'name':'task_development_status','arguments':{'task_id':'synthetic-'+SECRET,'attempt_id':'synthetic-attempt'}}}).encode()
        fields={'Host':'diagnostic.example.invalid','Content-Type':'application/json','Content-Length':str(len(raw))}
        if auth:fields['Authorization']='Bearer '+SECRET
        fields.update(headers or {});nl=chr(13)+chr(10)
        message=('POST '+path+' HTTP/1.1'+nl+nl.join(k+': '+v for k,v in fields.items())+nl+nl).encode()+raw
        h=self.handler.__new__(self.handler);h.rfile=io.BytesIO(message);h.wfile=io.BytesIO();h.connection=SimpleNamespace(gettimeout=lambda:None,settimeout=lambda n:None)
        h.client_address=('127.0.0.1',0);h.server=SimpleNamespace(server_port=0);h.close_connection=True
        logs=io.StringIO()
        factory=(lambda *a,**k:SimpleNamespace()) if service_error is None else (lambda *a,**k:(_ for _ in ()).throw(service_error))
        with patch('socket.socket',side_effect=AssertionError('NETWORK_FORBIDDEN')),patch.object(app,'MCPTaskService',side_effect=factory) as service,patch.object(app,'dispatch_rpc',side_effect=dispatch or (lambda *a,**k:{'jsonrpc':'2.0','id':1,'result':{}})) as rpc,contextlib.redirect_stderr(logs):
            h.handle_one_request()
        response=http.client.HTTPResponse(SimpleNamespace(makefile=lambda *a,**k:io.BytesIO(h.wfile.getvalue())));response.begin();body=response.read()
        text=logs.getvalue();records=[json.loads(line.split('diagnostic ',1)[1]) for line in text.splitlines() if line.startswith('task-center-app: diagnostic ')]
        self.assertNotIn(SECRET,text);self.assertNotIn(SECRET,body.decode())
        for record in records:self.assertEqual(set(record),{'event','stage','code'})
        return response.status,json.loads(body),records,text,service.call_count,rpc.call_count
    def rejected(self,code,expected_stage='MCP_TOOL_CALL'):
        def fail(*a,**k):raise ValueError(code)
        result=self.request(dispatch=fail);self.assertEqual(result[0],400);self.assertEqual(result[1],{'error':'invalid_request','error_description':'REQUEST_REJECTED'})
        self.assertEqual(result[2],[dict(event='MCP_REJECTION',stage=expected_stage,code=code)])
    def test_real_host_argument_rejection_is_internal_only(self):
        host=DevelopmentHost([])
        def dispatch(service,identity,config,value,*a,**k):return host.rpc(service,identity,value)
        result=self.request(value={'jsonrpc':'2.0','id':1,'method':'tools/call','params':{'name':'task_development_status','arguments':{'unexpected':SECRET}}},dispatch=dispatch)
        self.assertEqual(result[0],400);self.assertEqual(result[1]['error_description'],'REQUEST_REJECTED')
        self.assertEqual(result[2][0]['code'],'EXACT_DEVELOPMENT_ARGUMENTS_REQUIRED')
        self.assertEqual(result[2][0]['stage'],'MCP_TOOL_CALL')
    def test_fixed_binding_and_role_contract_codes_remain_private(self):
        for code in ('DEVELOPMENT_HOST_ACTION_REQUIRED','CURRENT_DEVELOPMENT_ROLE_REQUIRED','CANONICAL_DEVELOPMENT_IDENTITY_REQUIRED',
                     'CURRENT_PINNED_DEVELOPMENT_SCOPE_REQUIRED','CURRENT_FIXED_IMPORT_BINDING_REQUIRED','MCP_DEVELOPMENT_HOST_UNAVAILABLE'):
            with self.subTest(code=code):self.rejected(code)
    def test_unknown_messages_never_echo_even_with_newlines(self):
        for error,code in ((ValueError(SECRET+chr(10)+'forged=ADMIN'),'UNCLASSIFIED_VALUE_ERROR'),(TypeError(SECRET),'UNCLASSIFIED_TYPE_ERROR')):
            def fail(*a,**k):raise error
            result=self.request(dispatch=fail);self.assertEqual(result[0],400);self.assertEqual(result[1]['error_description'],'REQUEST_REJECTED')
            self.assertEqual(result[2][0]['code'],code);self.assertNotIn('forged=ADMIN',result[3])
    def test_absent_or_invalid_token_is_401_not_request_rejected(self):
        result=self.request(auth=False);self.assertEqual(result[0],401);self.assertEqual(result[1],{'error':'MCP_AUTH_REQUIRED'});self.assertEqual(result[4:],(0,0))
        self.auth.authenticate=lambda *a:None
        result=self.request();self.assertEqual(result[0],401);self.assertEqual(result[1],{'error':'MCP_AUTH_REQUIRED'});self.assertEqual(result[4:],(0,0))
        self.assertEqual(result[2],[dict(event='MCP_REJECTION',stage='MCP_AUTHENTICATE',code='MCP_AUTH_REQUIRED')])
    def test_authentication_and_service_binding_stages(self):
        def auth(*a):raise ValueError('OAUTH_CURRENT_FORMAL_SESSION_REQUIRED')
        self.auth.authenticate=auth;result=self.request();self.assertEqual(result[0],401);self.assertEqual(result[2][0]['stage'],'MCP_AUTHENTICATE')
        self.auth.authenticate=lambda *a:self.identity
        result=self.request(service_error=ValueError('DEVELOPMENT_OAUTH_IDENTITY_MISMATCH'))
        self.assertEqual(result[0],400);self.assertEqual(result[2][0]['stage'],'MCP_SERVICE_BINDING');self.assertEqual(result[5],0)
    def test_body_and_protocol_errors_remain_public_contract(self):
        for raw,stage,code in ((b'{','MCP_BODY','JSON_INVALID'),(b'[]','MCP_BODY','JSON_OBJECT_REQUIRED'),
            (json.dumps({'jsonrpc':'2.0','method':'tools/call','params':[]}).encode(),'MCP_PROTOCOL','JSON_OBJECT_REQUIRED')):
            result=self.request(raw=raw);self.assertEqual(result[0],400);self.assertEqual(result[1]['error_description'],code)
            self.assertEqual(result[2][0]['stage'],stage);self.assertEqual(result[2][0]['code'],code);self.assertEqual(result[4:],(0,0))
        result=self.request(raw=b'{}',headers={'Content-Length':'4'});self.assertEqual(result[2][0]['code'],'BODY_INCOMPLETE')
    def test_dcr_token_submit_alias_stages_keep_raw_fixed_code(self):
        def fail(*a):raise ValueError('DCR_OBJECT_REQUIRED')
        self.auth.register=fail;result=self.request(path='/oauth/register');self.assertEqual(result[2][0]['stage'],'DCR_REGISTER');self.assertEqual(result[1]['error'],'invalid_client_metadata')
        def fail(*a):raise ValueError('OAUTH_CODE_OR_PKCE_REJECTED')
        self.auth.exchange=fail;result=self.request(path='/oauth/token',raw=b'grant_type=synthetic');self.assertEqual(result[2][0]['stage'],'TOKEN');self.assertEqual(result[1]['error'],'invalid_grant')
        def fail(*a,**k):raise ValueError('EXACT_MCP_SUBMIT_REQUIRED')
        result=self.request(value={'jsonrpc':'2.0','id':1,'method':'tools/call','params':{'name':'task_submit','arguments':{}}},dispatch=fail)
        self.assertEqual(result[1]['error_description'],'MCP_REQUEST_CONTRACT_REJECTED');self.assertEqual(result[2][0]['code'],'EXACT_MCP_SUBMIT_REQUIRED');self.assertEqual(result[2][0]['stage'],'MCP_TASK_SUBMIT')
    def test_internal_error_stage_is_safe_and_success_has_no_rejection(self):
        def fail(*a,**k):raise RuntimeError(SECRET)
        result=self.request(dispatch=fail);self.assertEqual(result[0],500);self.assertEqual(result[2][0],dict(event='MCP_REJECTION',stage='MCP_TOOL_CALL',code='INTERNAL_ERROR'))
        result=self.request();self.assertEqual(result[0],200);self.assertEqual(result[2],[])

if __name__=='__main__':
    output=io.StringIO();result=unittest.TextTestRunner(stream=output,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(DiagnosticDelta))
    target=R.parents[1]/'tc-role-oauth-fix-20261205/acceptor-diagnostic-1245';target.mkdir(exist_ok=True)
    (target/'result.log').write_text(output.getvalue());print(output.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
