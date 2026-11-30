"""Synthetic signed accounts; real source/consumer/session/OAuth, not live login."""
import hashlib,json,unittest
from unittest.mock import patch
from urllib.parse import parse_qs,urlsplit
from task_center_provenance_source import HostProvenanceSource,DevelopmentExecutorMapper
from task_center_provenance_consumer import GuardedProvenanceConsumer
from task_center_handoff_runtime import FormalSessionStore,HostIdentityProvider
from task_center_handoff_backend import CanonicalHandoffBackend
from task_center_mcp_development import DevelopmentHost
from task_center_mcp_auth import MCPAuthorizationStore
from test_host_principal_bindings import ProvenanceConsumerTests,TASK
import task_center_development_identity_entry as entry

class DevelopmentFormalIdentityTests(unittest.TestCase):
    def setUp(self):
        self.f=ProvenanceConsumerTests();self.f.setUp();self.addCleanup(self.f.doCleanups)
        self.source=HostProvenanceSource(str(self.f.anchor_file),str(self.f.config_file))
        self.binding=dict(tenant_id='tenant-a',principal_id='developer-principal',project_id='project-a',task_id=TASK,
            spec_sha256='a'*64,checkpoint_sha256='b'*64,contract_sha256='c'*64,role_id='mcp-text-executor',role_version='v1',
            phase='EXECUTOR',review_kind=None,authority_identity={'issuer':'native','subject':'developer'},
            actions=['task_development_apply','task_development_status'],candidate_root=None,executor_profile=None)
        self.host=DevelopmentHost([self.binding])
        self.mapper=DevelopmentExecutorMapper(self.source,self.host)
    def formal(self):
        sessions=FormalSessionStore(self.f.connect,'tenant-a')
        with self.f.connect() as db:
            # Isolated FORMAL schema fixture only, never promotion of a real DB.
            db.execute('CREATE TABLE authority_runtime_profile(singleton INTEGER PRIMARY KEY,profile TEXT)')
            db.execute("INSERT INTO authority_runtime_profile VALUES (1,'FORMAL')")
        consumer=GuardedProvenanceConsumer(sessions,self.source,self.mapper)
        db=self.f.connect();self.addCleanup(db.close)
        identity=HostIdentityProvider('tenant-a',CanonicalHandoffBackend(sessions,consumer,'project-trust-root',db))
        sessions.bind_identity(identity)
        return sessions,identity
    def test_signed_developer_login_maps_only_self_executor_and_oauth_project(self):
        sessions,identity=self.formal()
        result,(token,csrf,expires)=identity.guarded_login(sessions,'dev','pw-dev')
        self.assertEqual(result,{'tenant_id':'tenant-a','principal_id':'developer-principal','roles':['TASK_EXECUTOR']})
        session=sessions.get(token);self.assertTrue(sessions.is_current_formal_session(session))
        store=MCPAuthorizationStore(self.f.connect,'tenant-a','https://formal.invalid','https://formal.invalid/mcp',
            current_formal_session=sessions.is_current_formal_session,authorization_identity=self.host.oauth_identity)
        redirect='https://chatgpt.com/connector_platform_oauth_redirect';verifier='v'*64
        client=store.register({'redirect_uris':[redirect]})
        import base64
        challenge=base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip('=')
        location=store.authorize(session,dict(response_type='code',client_id=client['client_id'],redirect_uri=redirect,
            code_challenge=challenge,code_challenge_method='S256',state='synthetic',resource=store.resource,scope='task:read task:submit'))
        issued=store.exchange(dict(grant_type='authorization_code',code=parse_qs(urlsplit(location).query)['code'][0],
            client_id=client['client_id'],redirect_uri=redirect,code_verifier=verifier,resource=store.resource))
        current=store.authenticate('Bearer '+issued['access_token'],'task:submit')
        self.assertEqual(current['principal_id'],'developer-principal');self.assertEqual(current['project_id'],'project-a')
        self.assertNotIn('TASK_CENTER_ADMIN',result['roles'])
    def test_wrong_secret_reviewer_wrong_task_or_unbound_principal_denied(self):
        sessions,identity=self.formal()
        for username,password in [('dev','wrong'),('rev','pw-rev')]:
            with self.assertRaisesRegex(ValueError,'FORMAL_PROVENANCE_UNAVAILABLE'):
                identity.guarded_login(sessions,username,password)
        for field,value in [('principal_id','another'),('task_id','another')]:
            old=self.host.bindings[0][field];self.host.bindings[0][field]=value
            with self.assertRaisesRegex(ValueError,'FORMAL_PROVENANCE_UNAVAILABLE'):
                identity.guarded_login(sessions,'dev','pw-dev')
            self.host.bindings[0][field]=old
        with self.f.connect() as db:self.assertEqual(db.execute('SELECT count(*) FROM task_center_sessions').fetchone()[0],0)
    def test_source_rotation_revokes_formal_session(self):
        sessions,identity=self.formal()
        _,(token,_,_)=identity.guarded_login(sessions,'dev','pw-dev')
        self.assertIsNotNone(sessions.get(token))
        self.f.write_config();self.assertIsNone(sessions.get(token))
    def test_entry_reuses_only_original_source_and_development_bootstrap(self):
        config=self.f.root/'development.json'
        config.write_text(json.dumps({'bindings':self.host.bindings}));config.chmod(0o600)
        args=['--anchor-public-key-file',str(self.f.anchor_file),'--host-provenance-config-file',str(self.f.config_file),
            '--mcp-development-config-file',str(config),'--db','/existing/canonical.sqlite','--tenant','tenant-a','--enable-mcp']
        def original(argv,**kw):
            self.assertNotIn('--host-provenance-config-file',argv)
            self.assertIn('/existing/canonical.sqlite',argv)
            self.assertIsInstance(kw['provenance_source'],HostProvenanceSource)
            binding=kw['provenance_source'].verify_login('dev','pw-dev')
            self.assertEqual(kw['principal_mapper'](binding)['roles'],['TASK_EXECUTOR'])
            return 0
        with patch.object(entry,'development_main',side_effect=original):self.assertEqual(entry.main(args),0)

if __name__=='__main__':unittest.main()
