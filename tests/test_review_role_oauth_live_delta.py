"""Only installed-mail/fixed-import preimage adaptation, not original six tests."""
from pathlib import Path
import ast,base64,importlib.util,io,json,sqlite3,subprocess,sys,tarfile,tempfile,unittest
R=Path(__file__).resolve().parents[1];D=R.parents[1]/'tc-role-oauth-fix-20261205'
C=R/'deploy/tc-review-oauth-live-preimage-20261205'
sys.path[:0]=[str(C/'scripts'),str(R/'scripts'),str(R/'tests'),str(R/'producer-test-assets/deps')]
for name in ('task_center_mcp_auth','task_center_mcp_development','task_center_app'):
    spec=importlib.util.spec_from_file_location(name,C/'scripts'/(name+'.py'))
    module=importlib.util.module_from_spec(spec);sys.modules[name]=module;spec.loader.exec_module(module)
import test_review_role_oauth_delta as helper

class LivePreimageOAuthDelta(unittest.TestCase):
    def test_only_original_oauth_hunks_changed_mail_and_fixed_authority_preserved(self):
        with tarfile.open(D/'LIVE-PREIMAGE-FOR-C30F.tar.gz') as tar:
            before={n:tar.extractfile('live/scripts/'+n).read() for n in ('task_center_app.py','task_center_mcp_auth.py','task_center_mcp_development.py')}
        def node(raw,name,cls=None):
            tree=ast.parse(raw)
            body=next(x for x in tree.body if isinstance(x,ast.ClassDef) and x.name==cls).body if cls else tree.body
            return ast.dump(next(x for x in body if isinstance(x,ast.FunctionDef) and x.name==name))
        self.assertEqual(node(before['task_center_app.py'],'main'),node((C/'scripts/task_center_app.py').read_bytes(),'main'))
        for name in ('_fixed_import_authority','rpc'):
            self.assertEqual(node(before['task_center_mcp_development.py'],name,'DevelopmentHost'),node((C/'scripts/task_center_mcp_development.py').read_bytes(),name,'DevelopmentHost'))
        with tempfile.TemporaryDirectory() as td:
            root=Path(td);(root/'scripts').mkdir()
            for n in before:(root/'scripts'/n).write_bytes((C/'scripts'/n).read_bytes())
            subprocess.check_call(['git','apply','--reverse','--unsafe-paths','--directory='+str(root),str(C/'runtime-only.patch')])
            for n,raw in before.items():self.assertEqual((root/'scripts'/n).read_bytes(),raw)
            subprocess.check_call(['git','apply','--check','--unsafe-paths','--directory='+str(root),str(C/'runtime-only.patch')])
            subprocess.check_call(['git','apply','--unsafe-paths','--directory='+str(root),str(C/'runtime-only.patch')])
            for n in before:self.assertEqual((root/'scripts'/n).read_bytes(),(C/'scripts'/n).read_bytes())
    def test_live_variant_authorize_three_roles_and_wrong_phase_negative(self):
        f=helper.ReviewRoleOAuthDelta('runTest');f.setUp();self.addCleanup(f.doCleanups)
        for name in ('qa','security','acceptor'):
            response,client,verifier=f.authorize(name);self.assertEqual(response[0],302)
            status,_,body=f.exchange(response,client,verifier);self.assertEqual(status,200)
            identity=f.store.authenticate('Bearer '+json.loads(body)['access_token'],'task:submit')
            self.assertEqual(identity['principal_id'],name)
            self.assertEqual({x['name'] for x in f.host.visible(identity)},{'task_development_status','task_development_finalize' if name=='acceptor' else 'task_development_review'})
        f.host.bindings[0]['phase']='ACCEPTOR'
        self.assertEqual(f.authorize('qa')[0][0],400)
        self.assertEqual(f.authorize('unbound')[0][0],400)
        self.assertTrue(hasattr(f.host,'_fixed_import_authority'))
        for name in ('task_center_app','task_center_mcp_auth','task_center_mcp_development'):
            self.assertTrue(Path(sys.modules[name].__file__).is_relative_to(C))

if __name__=='__main__':
    output=io.StringIO();result=unittest.TextTestRunner(stream=output,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(LivePreimageOAuthDelta))
    (D/'live-adaptation-result.log').write_text(output.getvalue());print(output.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
