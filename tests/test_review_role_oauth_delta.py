"""Synthetic sessions, real HTTP/OAuth store/host; no sockets or business work."""
import ast,base64,copy,hashlib,http.client,io,json,sqlite3,subprocess,sys,tempfile,unittest
from pathlib import Path
from types import SimpleNamespace
from urllib.parse import urlencode,urlsplit,parse_qs
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/'scripts'),str(ROOT/'producer-test-assets/deps')]
from task_center_app import build_handler
from task_center_mcp_auth import MCPAuthorizationStore
from task_center_mcp_development import DevelopmentHost
from task_center_session_auth import SessionStore,FileTestIdentityProvider,password_hash

class ReviewRoleOAuthDelta(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.db=self.root/'synthetic.sqlite'
        def connect():
            db=sqlite3.connect(self.db);db.row_factory=sqlite3.Row;return db
        self.connect=connect;self.sessions=SessionStore(connect,'tenant-a')
        self.rows=[];users={}
        for name,role,phase,kind,action in (
            ('qa','TASK_REVIEWER','REVIEWER','QA','task_development_review'),
            ('security','TASK_REVIEWER','REVIEWER','SECURITY','task_development_review'),
            ('acceptor','TASK_ACCEPTOR','ACCEPTOR',None,'task_development_finalize'),
            ('developer','TASK_EXECUTOR','EXECUTOR',None,'task_development_apply')):
            self.rows.append(dict(tenant_id='tenant-a',principal_id=name,project_id='project-a',task_id='task-a',
                spec_sha256='a'*64,checkpoint_sha256='b'*64,contract_sha256='c'*64,role_id=name,role_version='v1',
                phase=phase,review_kind=kind,authority_identity={'issuer':'synthetic','subject':name},
                actions=['task_development_status',action],candidate_root=str(self.root/('candidate-'+name)),executor_profile=None))
            users[name]=dict(enabled=True,password_hash=password_hash('SYNTHETIC_PASSWORD',rounds=1000),tenant_id='tenant-a',principal_id=name,roles=[role])
        for name,role in (('unbound','TASK_REVIEWER'),('wrong-role','TASK_ACCEPTOR'),('viewer','TASK_VIEWER'),('admin','TASK_CENTER_ADMIN')):
            users[name]=dict(enabled=True,password_hash=password_hash('SYNTHETIC_PASSWORD',rounds=1000),tenant_id='tenant-a',principal_id=name,roles=[role])
        path=self.root/'users.json';path.write_text(json.dumps({'users':users}));path.chmod(0o600)
        self.provider=FileTestIdentityProvider(str(path));self.host=DevelopmentHost(self.rows)
        self.callback='http://127.0.0.1:8989/oauth/callback';self.resource='https://oauth.example.invalid/mcp'
        self.store=MCPAuthorizationStore(connect,'tenant-a','https://oauth.example.invalid',self.resource,
            trusted_redirect_uris=[self.callback],authorization_identity=self.host.oauth_identity)
        self.handler=build_handler(str(self.db),b'SYNTHETIC_AUTHORITY','tenant-a','fixture',
            model_master_key=base64.urlsafe_b64encode(b'S'*32),identity_provider=self.provider,session_store=self.sessions,external_origin='https://oauth.example.invalid',
            mcp_auth_store=self.store,mcp_development_host=self.host)
        self.no_socket=patch('socket.socket',side_effect=AssertionError('NETWORK_FORBIDDEN'));self.no_socket.start();self.addCleanup(self.no_socket.stop)
    def request(self,path,body=None,cookie=None,form=False):
        method='POST' if body is not None else 'GET';data=(urlencode(body).encode() if form else json.dumps(body).encode()) if body is not None else b''
        headers=['Host: oauth.example.invalid','Origin: https://oauth.example.invalid']
        if cookie:headers.append('Cookie: '+cookie)
        if body is not None:headers+=['Content-Length: '+str(len(data)),'Content-Type: '+('application/x-www-form-urlencoded' if form else 'application/json')]
        nl=chr(13)+chr(10);raw=(method+' '+path+' HTTP/1.1'+nl+nl.join(headers)+nl+nl).encode()+data
        h=self.handler.__new__(self.handler);h.rfile=io.BytesIO(raw);h.wfile=io.BytesIO();h.connection=SimpleNamespace(gettimeout=lambda:None,settimeout=lambda n:None)
        h.client_address=('127.0.0.1',0);h.server=SimpleNamespace(server_port=0);h.close_connection=True
        h.handle_one_request();response=http.client.HTTPResponse(SimpleNamespace(makefile=lambda *a,**k:io.BytesIO(h.wfile.getvalue())))
        response.begin();return response.status,response.headers,response.read()
    def authorize(self,name,scope='task:read task:submit',**overrides):
        code,h,body=self.request('/api/session/login',dict(username=name,password='SYNTHETIC_PASSWORD'));self.assertEqual(code,200)
        cookie=h.get_all('Set-Cookie')[0].split(';',1)[0]
        code,h,body=self.request('/oauth/register',{'redirect_uris':[self.callback]});self.assertEqual(code,201)
        client=json.loads(body)['client_id'];verifier='v'*64
        challenge=base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip('=')
        params=dict(response_type='code',client_id=client,redirect_uri=self.callback,code_challenge=challenge,
            code_challenge_method='S256',state='synthetic-only',resource=self.resource,scope=scope)
        params.update(overrides)
        return self.request('/oauth/authorize?'+urlencode(params),cookie=cookie),client,verifier
    def exchange(self,response,client,verifier):
        code=parse_qs(urlsplit(response[1]['Location']).query)['code'][0]
        return self.request('/oauth/token',dict(grant_type='authorization_code',code=code,client_id=client,
            redirect_uri=self.callback,code_verifier=verifier,resource=self.resource),form=True)
    def test_three_roles_authorize_exchange_bearer_stay_own_task_actions(self):
        before=copy.deepcopy(self.host.bindings)
        for name in ('qa','security','acceptor'):
            response,client,verifier=self.authorize(name,principal_id='developer',project_id='forged',candidate_root='/forged',review_kind='forged')
            self.assertEqual(response[0],302,response[2])
            status,_,body=self.exchange(response,client,verifier);self.assertEqual(status,200,body)
            identity=self.store.authenticate('Bearer '+json.loads(body)['access_token'],'task:submit')
            self.assertEqual((identity['tenant_id'],identity['principal_id'],identity['project_id']),('tenant-a',name,'project-a'))
            names={t['name'] for t in self.host.visible(identity)}
            self.assertEqual(names,{'task_development_status','task_development_finalize' if name=='acceptor' else 'task_development_review'})
            for forbidden in ('task_development_apply',):
                with self.assertRaisesRegex(ValueError,'DEVELOPMENT_HOST_ACTION_REQUIRED'):
                    self.host.rpc(None,identity,{'jsonrpc':'2.0','method':'tools/call','params':{'name':forbidden,'arguments':{'task_id':'task-a','attempt_id':'a','request_id':'r'}}})
        self.assertEqual(self.host.bindings,before)
    def test_unbound_wrong_phase_wrong_tenant_and_ordinary_roles_rejected(self):
        for name in ('unbound','wrong-role','viewer'):
            self.assertIn(self.authorize(name)[0][0],(400,403))
        for field,value in (('tenant_id','other'),('phase','ACCEPTOR')):
            original=copy.deepcopy(self.host.bindings)
            self.host.bindings[0][field]=value
            self.assertEqual(self.authorize('qa')[0][0],400)
            self.host.bindings=original
        with self.assertRaisesRegex(ValueError,'EXACT_DEVELOPMENT_HOST_ROLE_REQUIRED'):
            DevelopmentHost([dict(self.rows[0],review_kind=None)])
    def test_scope_is_derived_from_original_binding_not_role_name(self):
        self.host.bindings[0]['actions']=['task_development_status']
        self.assertEqual(self.authorize('qa')[0][0],400)
        self.assertEqual(self.authorize('qa',scope='task:read')[0][0],302)
        self.assertEqual(self.authorize('security',scope='root:all')[0][0],400)
    def test_executor_and_admin_original_paths_and_pkce_redirect_unchanged(self):
        for name in ('developer','admin'):
            response,client,verifier=self.authorize(name);self.assertEqual(response[0],302)
            self.assertEqual(self.exchange(response,client,'incorrect')[0],400)
            self.assertEqual(self.exchange(response,client,verifier)[0],200)
        self.assertEqual(self.authorize('qa',redirect_uri=self.callback+'/wrong')[0][0],400)
        self.assertEqual(self.authorize('qa',code_challenge_method='plain')[0][0],400)
    def test_original_downstream_task_review_root_and_separation_guards_unchanged(self):
        base=subprocess.check_output(['git','-C',str(ROOT),'show','bfd603f7b67a1d0dcb1eaf0f5a954df3c15d5d94:scripts/task_center_mcp_development.py']).decode()
        current=(ROOT/'scripts/task_center_mcp_development.py').read_text()
        def method(text):
            cls=next(n for n in ast.parse(text).body if isinstance(n,ast.ClassDef) and n.name=='DevelopmentHost')
            return ast.dump(next(n for n in cls.body if isinstance(n,ast.FunctionDef) and n.name=='rpc'))
        self.assertEqual(method(base),method(current))
        for guard in ('CURRENT_PINNED_DEVELOPMENT_SCOPE_REQUIRED','CURRENT_DEVELOPMENT_ROLE_REQUIRED','CANONICAL_DEVELOPMENT_IDENTITY_REQUIRED',
                      "b['candidate_root']","b['review_kind']"):
            self.assertIn(guard,current)
    def test_missing_resolver_or_cross_project_binding_never_falls_back(self):
        self.store._authorization_identity=None
        self.assertEqual(self.authorize('qa')[0][0],400)
        self.store._authorization_identity=self.host.oauth_identity
        self.host.bindings.append(dict(self.rows[0],task_id='task-b',project_id='another-project'))
        self.assertEqual(self.authorize('qa')[0][0],400)

if __name__=='__main__':
    output=io.StringIO();result=unittest.TextTestRunner(stream=output,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(ReviewRoleOAuthDelta))
    target=ROOT.parents[1]/'tc-role-oauth-fix-20261205/result.log'
    target.write_text(output.getvalue());print(output.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
