"""Real local read-only HTTP seam with synthetic session and host grant."""
import json
import sqlite3
import threading
import unittest
from http.server import HTTPServer
from urllib.request import Request,build_opener,ProxyHandler
from urllib.error import HTTPError
from test_finance_spec_delta import AccountingTests as Base
from task_center_app import build_handler
from task_center_session_auth import SessionStore

class FinanceReaderTests(unittest.TestCase):
    setUp=Base.setUp
    tearDown=Base.tearDown
    provider=Base.provider
    model=Base.model
    role=Base.role
    qualify=Base.qualify
    assigned=Base.assigned
    parsed=Base.parsed
    execute=Base.execute
    prepare=Base.prepare
    def test_minimal_reader_no_admin_no_write_no_tenant_shortcut(self):
        self.prepare();scope=self.authority_source.resolve_task_binding(self.control.context,'demo-b')
        class Authority:
            changed={}
            def resolve_task_binding(inner,ctx,tid):return dict(scope,task_id=tid,**inner.changed)
            def authorize_finance_read(inner,ctx,res):
                return ctx['principal_id']=='synthetic-finance-reader' and all(res[k]==scope[k] for k in ('tenant_id','customer_id','project_id','assistant_id'))
            def resolve_billing_rule(inner,*a):return None
        source=Authority()
        def connect():
            db=sqlite3.connect(self.db);db.row_factory=sqlite3.Row;return db
        sessions=SessionStore(connect,'tenant-a')
        allowed=sessions.create({'tenant_id':'tenant-a','principal_id':'synthetic-finance-reader','roles':['SYNTHETIC_READER']})[0]
        denied=sessions.create({'tenant_id':'tenant-a','principal_id':'other-same-tenant','roles':['TASK_CENTER_ADMIN']})[0]
        handler=build_handler(self.db,b'0123456789abcdef0123456789abcdef','tenant-a','viewer',
          model_master_key=self.master,session_store=sessions,external_origin='https://finance.example.invalid',finance_metadata_authority=source)
        server=HTTPServer(('127.0.0.1',0),handler);thread=threading.Thread(target=server.serve_forever,daemon=True);thread.start()
        opener=build_opener(ProxyHandler({}))
        def get(cookie=None,query='task_id=demo-b'):
            headers={'Host':'finance.example.invalid'}
            if cookie:headers['Cookie']=SessionStore.COOKIE+'='+cookie
            request=Request('http://127.0.0.1:%s/api/finance/usage?%s'%(server.server_port,query),headers=headers)
            try:
                with opener.open(request,timeout=3) as r:return r.status,json.loads(r.read())
            except HTTPError as e:return e.code,json.loads(e.read())
        try:
            before=self.control.db.execute('PRAGMA data_version').fetchone()[0]
            status,view=get(allowed);self.assertEqual(status,200,view)
            self.assertEqual(view['known_totals']['input_tokens']['known_subtotal'],10)
            self.assertEqual(before,self.control.db.execute('PRAGMA data_version').fetchone()[0])
            for forbidden in ('payload_json','result_json','messages','secret_cipher'):
                self.assertNotIn(forbidden,str(view))
            self.assertEqual(get()[0],401)
            self.assertEqual(get(denied)[0],403)
            self.assertEqual(get(allowed,'task_id=demo-b&customer_id=other')[0],403)
            self.assertEqual(get(allowed,'task_id=forged')[0],403)
            source.changed={'assistant_id':'other-assistant'};self.assertEqual(get(allowed)[0],403)
            source.changed={'customer_id':'other-customer'};self.assertEqual(get(allowed)[0],403)
        finally:server.shutdown();server.server_close();thread.join(2)

if __name__=='__main__':unittest.main()
