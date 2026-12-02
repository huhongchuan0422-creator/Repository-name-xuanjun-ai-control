"""Synthetic d3 overlay integration only: no listener, supplier, TC mutation."""
import base64,io,json,sqlite3,tempfile,unittest
from email.message import Message
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
from scripts.pr122_customer_mail_adapter import local_center
from scripts import pr122_customer_ops as ops
from scripts.pr122_customer_core import Denied
from scripts.pr122_customer_http import App,COOKIE
from scripts.community_mail_delivery import read_local_sink,local_sink_configuration

class D3MailAdapter(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
  self.ws=Path(self.tmp.name)
  self.cfg={'deployment_profile':'OFFICIAL_LOGIN_ONLY_V1','keys':{'synth':base64.b64encode(b'A'*32).decode()},'active_key':'synth','providers':{'smtp':{'host':'smtp.local.invalid','port':587,'tls_mode':'starttls','username':'synthetic','sender':'sink@local.invalid','password':'synthetic-shape'}},'local_mail':{'mode':'LOCAL_ONLY','root':str(self.ws/'center'),'sink':str(self.ws/'sink')}}
  for name in ['socket.socket','socket.create_connection','smtplib.SMTP','smtplib.SMTP_SSL','urllib.request.urlopen']:
   p=patch(name,side_effect=AssertionError('NETWORK_NOT_ALLOWED'));p.start();self.addCleanup(p.stop)
 def request(self,op,body=None,cookie=None):
  app=App(lambda:local_center(self.cfg),None,'https://wenwenwenyiyiyi.work',self.ws,source_identity=lambda *_:'synthetic-test-source',deployment_profile='OFFICIAL_LOGIN_ONLY_V1')
  h=app.handler().__new__(app.handler());h.path='/customer/center/api/'+op;h.command='POST' if body is not None else 'GET';h.connection=SimpleNamespace(settimeout=lambda _:None)
  raw=json.dumps(body).encode() if body is not None else b'';h.rfile=io.BytesIO(raw);h.headers=Message()
  for k,v in {'Host':'wenwenwenyiyiyi.work','Origin':'https://wenwenwenyiyiyi.work','Content-Type':'application/json','Content-Length':str(len(raw))}.items():h.headers[k]=v
  if cookie:h.headers['Cookie']=cookie
  responses=[];h.reply=lambda status,value,**kw:responses.append((status,value,kw));h.execute();return responses[0]
 def test_actual_http_register_verify_login_session_independent_readback(self):
  address='synthetic@local-mail.invalid';password='synthetic-password-123'
  self.assertEqual(self.request('register',{'email':address,'password':password})[0],200)
  snap=read_local_sink(self.ws/'sink');self.assertFalse(snap['network_delivery']);self.assertEqual(len(snap['records']),1)
  c=local_center(self.cfg)
  try:
   row=c.db.execute('SELECT * FROM outbox').fetchone();token=json.loads(c.decrypt(row['payload'],'outbox:'+row['id']))['token'];self.assertEqual(row['status'],'ACCEPTED')
   self.assertEqual(c.db.execute('SELECT detail FROM mail_provider_attempts').fetchone()[0],'LOCAL_SINK_PERSISTED')
  finally:c.db.close()
  self.assertEqual(self.request('verify',{'token':token,'password':password})[0],200)
  self.assertEqual(self.request('verify',{'token':token,'password':password})[0],403)
  status,value,headers=self.request('login',{'email':address,'password':password});self.assertEqual(status,200);self.assertNotIn('token',value)
  cookie=headers['cookie'].split(';')[0];self.assertTrue(cookie.startswith(COOKIE+'='))
  self.assertEqual(self.request('me',cookie=cookie)[0],200)
  c=local_center(self.cfg)
  try:
   self.assertEqual(c.session(cookie.split('=',1)[1]),value['user_id']);self.assertTrue(c.check_integrity())
  finally:c.db.close()
  db=sqlite3.connect('file:'+str(self.ws/'center/center.sqlite')+'?mode=ro',uri=True)
  try:
   self.assertEqual(db.execute('SELECT verified FROM accounts').fetchone()[0],1);self.assertEqual(db.execute('SELECT count(*) FROM sessions').fetchone()[0],1)
  finally:db.close()
 def test_unknown_not_resubmitted(self):
  bindings,transports=local_sink_configuration(self.ws/'sink');transport=next(iter(transports.values()))
  with patch.object(transport,'submit',return_value={'outcome':'UNKNOWN','detail_code':'TRANSPORT_UNCERTAIN'}) as submitted:
   c=ops.factory(self.cfg,mail_configuration=(bindings,transports))
   try:
    c.register('unknown@local-mail.invalid','synthetic-password-123');c.register('unknown@local-mail.invalid','synthetic-password-123');self.assertEqual(submitted.call_count,1);self.assertEqual(c.db.execute('SELECT outcome FROM mail_provider_attempts').fetchone()[0],'UNKNOWN')
   finally:c.db.close()
 def test_original_production_shape_and_isolation_refusals(self):
  self.assertEqual(ops.isolated_root({}),ops.ROOT)
  with self.assertRaises(Denied):local_center({})
  self.cfg['local_mail']['root']=str(ops.ROOT)
  with self.assertRaises(Denied):local_center(self.cfg)
 def test_deployed_backup_snapshot_retained(self):
  src=sqlite3.connect(':memory:');dst=sqlite3.connect(':memory:')
  try:
   src.execute('CREATE TABLE keep(v)');src.execute('INSERT INTO keep VALUES(1)');src.commit();ops.copy_sqlite_snapshot(src,dst);self.assertEqual(dst.execute('SELECT v FROM keep').fetchone()[0],1)
  finally:src.close();dst.close()

if __name__=='__main__':unittest.main()
