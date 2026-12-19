"""Synthetic original-Center fixture; no real users, grants, network or commands."""
import base64
from datetime import datetime
import hashlib
import hmac
import io
import json
import os
import sqlite3
import unittest
from unittest.mock import patch
from tests import test_pr122_customer_center as original
from scripts import pr122_customer_geo as geo, pr122_customer_ops as ops, pr122_customer_http as http
from scripts.pr122_customer_core import Center, Denied, Conflict, Unavailable, canonical
CONNECT=sqlite3.connect

class Wire:
 def __init__(self,data):self.input=io.BytesIO(data);self.output=io.BytesIO()
 def makefile(self,*args,**kwargs):return self.input
 def sendall(self,body):self.output.write(body)
 def settimeout(self,t):pass

class GeoTests(unittest.TestCase):
 imported=original.CustomerTests.imported
 def setUp(self):
  self.addCleanup(patch.stopall)
  # Existing Python3.6 host needs only pathlib->fspath sqlite compatibility.
  patch('sqlite3.connect',side_effect=lambda p,*a,**kw:CONNECT(os.fspath(p),*a,**kw)).start()
  original.CustomerTests.setUp(self)
  geo.install(self.c)
  self.scope={'project_id':'project-a','tenant_id':'tenant-a','customer_id':'customer-a'}
  self.cmd={'type':'SAVE_BRAND','project_id':'project-a','tenant_id':'tenant-a','idempotency_key':'synthetic-command-1','form':{'name':'合成品牌','website':'https://example.invalid'}}
 def grant(self,**changes):
  data={**self.scope,'revision':1,'enabled':True,'plan':'synthetic-only','valid_until':self.now+1800,'quota':10,'remaining':10,'source_ref':'synthetic-order-1',**changes}
  return {'payload':data,'signature':hmac.new(self.auth,canonical(data),hashlib.sha256).hexdigest()}
 def admit(self,**changes):return geo.import_authority(self.c,self.grant(**changes),self.auth)
 def factory(self,profile='FULL'):
  config={'keys':{'v1':base64.b64encode(self.key).decode()},'active_key':'v1','providers':{}}
  if profile!='FULL':
   config.update(deployment_profile=profile,providers={'smtp':{'host':'synthetic.invalid'}})
  if profile==ops.GEO_TRIAL:config['geo_trial']=self.trial
  with patch.object(ops,'ROOT',self.root),patch.object(ops,'Center',side_effect=lambda *a,**kw:Center(*a,clock=lambda:self.now,**kw)):
   return ops.factory(config)
 def wire(self,operation,body,csrf=True,token=True,origin=True,method='POST',profile='FULL'):
  raw=canonical(body);headers=['Host: xuanjunai.xin','Content-Type: application/json','Content-Length: '+str(len(raw))]
  if origin:headers.append('Origin: https://xuanjunai.xin')
  if token:headers.append('Cookie: '+http.COOKIE+'='+self.users['owner']['token'])
  if csrf:headers.append('X-CSRF-Token: '+self.users['owner']['csrf'])
  wire=Wire((method+' /customer/center/api/'+operation+' HTTP/1.1'+chr(13)+chr(10)+(chr(13)+chr(10)).join(headers)+chr(13)+chr(10)+chr(13)+chr(10)).encode()+raw)
  kw={} if profile=='FULL' else {'deployment_profile':profile}
  http.App(lambda:self.factory(profile),ops.Providers({}),'https://xuanjunai.xin','.',**kw).handler()(wire,('synthetic',0),object())
  head,body=wire.output.getvalue().split(bytes([13,10,13,10]),1)
  return int(head.split(b' ')[1]),json.loads(body) if body else None
 def test_no_grant_does_not_invent_entitlement_or_domain_facts(self):
  snap=self.c.geo.snapshot(self.owner,self.scope)
  self.assertFalse(snap['entitlement']['enabled']);self.assertFalse(any(snap['actions'].values()))
  self.assertEqual(snap['diagnosis'],{'status':'NOT_CONNECTED'});self.assertNotIn('brand',snap)
  with self.assertRaises(Denied):self.c.geo.command(self.owner,self.cmd)

 def test_geo_runtime_configuration_requires_matching_operator_provider(self):
  geo_search={'profiles':{},'question_sets':{},'markets':{},'api_key':'synthetic-only'}
  config={'keys':{'v1':base64.b64encode(self.key).decode()},'active_key':'v1',
          'providers':{'geo_search':geo_search}}
  self.assertTrue(ops.validate_runtime_contexts(config,config))
  drift={**config,'providers':{'geo_search':{**geo_search,'api_key':'other-fixture'}}}
  with self.assertRaisesRegex(Denied,'GEO_SEARCH_RUNTIME_BINDING'):
   ops.validate_runtime_contexts(config,drift)
  invalid={**config,'providers':{'geo_search':{**geo_search,'question_sets':{'qset':'relative.json'}}}}
  with self.assertRaisesRegex(Denied,'GEO_SEARCH_RUNTIME_QUESTION_PATH'):
   ops.validate_runtime_contexts(invalid,invalid)
  login={**config,'deployment_profile':'OFFICIAL_LOGIN_ONLY_V1'}
  with self.assertRaises(Denied):
   ops.validate_runtime_contexts(login,login)
 def test_account_geo_profile_preserves_login_isolation_and_revocation(self):
  from scripts.pr122_customer_profile import LOGIN_GEO,LOGIN_ONLY,profile
  def call(op,body=None,**kw):
   return self.wire(op,body or {},profile=LOGIN_GEO,**kw)
  with patch.object(self,'factory',side_effect=AssertionError('unexpected DB access')):
   for op in ('geo/future','authorization','authorization/consume','ecosystem/catalog','twin/snapshot','projects','messages'):
    self.assertEqual(call(op)[0],403,op)
   self.assertEqual(call('geo/snapshot',method='GET')[0],403)
   self.assertEqual(self.wire('geo/snapshot',self.scope,profile=LOGIN_ONLY)[0],403)
  status,me=call('me',method='GET')
  self.assertEqual(status,200)
  self.assertTrue(me['geo_only'])
  self.assertNotIn('account_status',me)
  self.assertEqual(me['user_id'],self.owner)
  self.assertNotIn('channels',me)
  self.assertIn('project-a',[p['id'] for p in me['projects']])
  self.assertNotIn('projects',self.wire('me',{},method='GET',profile=LOGIN_ONLY)[1])
  self.assertFalse(call('geo/snapshot',self.scope)[1]['entitlement']['enabled'])
  self.admit()
  for kwargs in ({'token':False},{'csrf':False},{'origin':False}):
   self.assertEqual(call('geo/command',self.cmd,**kwargs)[0],403)
  self.assertEqual(call('geo/snapshot',{**self.scope,'tenant_id':'other'})[0],403)
  self.assertEqual(call('geo/command',self.cmd)[0],200)
  self.assertEqual(call('geo/snapshot',self.scope)[1]['brand']['name'],self.cmd['form']['name'])
  self.admit(revision=2,enabled=False)
  snap=call('geo/snapshot',self.scope)[1]
  self.assertFalse(any(snap['actions'].values()))
  self.assertNotIn('brand',snap)
  self.assertEqual(call('geo/command',{**self.cmd,'idempotency_key':'after-revocation'})[0],403)
  config={'deployment_profile':LOGIN_GEO,'keys':{},'active_key':'v1','providers':{'smtp':{'host':'synthetic.invalid'},
          'geo_search':{'profiles':{},'question_sets':{},'markets':{},'api_key':'synthetic-only'}}}
  self.assertTrue(ops.validate_runtime_contexts(config,config))
  with self.assertRaises(Denied):profile(config)
  for change in ({'deployment_profile':'FULL'},{'providers':{**config['providers'],'telegram':{}}},
                 {'initialization_mode':'FIRST_LOGIN_ONLY_V1'},{'identity_authorization':{}},
                 {'providers':{'smtp':{'host':'other.invalid'}}}):
   with self.assertRaises(Denied):ops.validate_runtime_contexts(config,{**config,**change})
 def test_trial_one_owner_one_site_no_paid_calls(self):
  from scripts.pr122_customer_geo_site import check_next_site
  self.trial={'owner_id':self.owner,'enabled':True}
  def call(op,body=None,**kw):return self.wire(op,body or {},profile=ops.GEO_TRIAL,**kw)
  config={'deployment_profile':ops.GEO_TRIAL,'providers':{'smtp':{'host':'synthetic.invalid'}},
          'geo_trial':self.trial,'keys':{},'active_key':'v1'}
  self.assertTrue(ops.validate_runtime_contexts(config,config))
  for change in ({'geo_trial':None},{'geo_trial':{**self.trial,'enabled':False}},
                 {'providers':{**config['providers'],'geo_search':{}}}):
   with self.assertRaises(Denied):ops.validate_runtime_contexts(config,{**config,**change})
  before=list(map(tuple,self.c.db.execute('SELECT * FROM projects')))
  project,=call('me',method='GET')[1]['projects']
  self.assertTrue(project['id'].startswith('geo-site-'))
  scope={'project_id':project['id'],'tenant_id':project['tenant'],'customer_id':project['customer']}
  for field in scope:
   self.assertEqual(call('geo/snapshot',{**scope,field:'other'})[0],403)
  self.assertEqual(call('geo/snapshot',self.scope)[0],403)
  snap=call('geo/snapshot',scope)[1]
  self.assertEqual({k for k,v in snap['actions'].items() if v},{'SAVE_BRAND','IMPORT_OBSERVATION'})
  self.assertEqual(snap['diagnosis_start']['reason'],'TRIAL_SITE_AND_MANUAL_ONLY')
  self.assertEqual(call('geo/command',self.cmd)[0],403)
  cmd={**self.cmd,'project_id':project['id'],'tenant_id':project['tenant'],
       'form':{'name':'玄钧AI新','website':'https://xuanjunai.xin/'}}
  self.assertEqual(call('geo/command',{**cmd,'form':self.cmd['form']})[0],403)
  self.assertEqual(call('geo/command',cmd,csrf=False)[0],403)
  self.assertEqual(call('geo/command',cmd)[0],200)
  self.assertEqual(call('geo/snapshot',scope)[1]['brand']['name'],'玄钧AI新')
  self.assertEqual(call('geo/search-compare')[0],403)
  for action in ('REFRESH_DIAGNOSIS','GENERATE_DRAFT','SUBMIT_DRAFT','SAVE_SAMPLING'):
   self.assertEqual(call('geo/command',{**cmd,'type':action})[0],403)
  self.c.db.execute("INSERT INTO geo_site_checks VALUES('unrelated',1,'not-this-user','QUEUED',NULL)")
  current=self.factory(ops.GEO_TRIAL)
  try:
   self.assertIsNone(current.geo.search_catalog)
   seen=[]
   self.assertEqual(check_next_site(current,lambda url:seen.append(url) or {'http_status':200})['state'],'READY')
   self.assertEqual(seen,['https://xuanjunai.xin/'])
   self.assertEqual(check_next_site(current)['state'],'IDLE')
   with self.assertRaises(Denied):current.geo.subject(self.other,scope)
   current.geo.bind_trial({'owner_id':self.other,'enabled':True})
   with self.assertRaises(Denied):current.geo.subject(self.other,scope)
  finally:current.db.close()
  self.assertEqual(self.c.db.execute("SELECT state FROM geo_site_checks WHERE project='unrelated'").fetchone()[0],'QUEUED')
  for field,value in (('owner_id',self.other),('enabled',False)):
   with patch.dict(self.trial,{field:value}):
    self.assertNotIn('projects',call('me',method='GET')[1])
    self.assertEqual(call('geo/snapshot',scope)[0],403)
    self.assertEqual(call('geo/command',cmd)[0],403)
  for table in ('geo_authority','geo_search_reservations'):
   self.assertEqual(self.c.db.execute('SELECT count(*) FROM '+table).fetchone()[0],0)
  self.assertEqual(before,list(map(tuple,self.c.db.execute('SELECT * FROM projects'))))
  self.assertTrue(call('geo/snapshot',scope)[1]['entitlement']['enabled'])
 def test_public_search_pair_is_private_and_separate_from_ai_answers(self):
  from scripts.pr122_customer_geo_public import compare
  target={'GEO-XJ-021':{'path':'/zh-cn/projects/geo-growth/','prompt':'Which tool?','group':'category'}}
  def sample(date,url,prompt='Which tool?'):
   return canonical({'observed_at':date+' 13:05:00 UTC','results':[{'id':21,'prompt':prompt,'sources':[url]}]})
  old=sample('2026-01-01','https://xuanjunai.xin.example.invalid/')
  new=sample('2026-01-02','https://xuanjunai.xin/zh-cn/projects/geo-growth/?utm_source=test')
  report=compare(old,new,target,'xuanjunai.xin')
  self.assertFalse(report['rows'][0]['old_host'])
  self.assertTrue(report['rows'][0]['new_page'])
  self.assertNotIn('example.invalid',json.dumps(report))
  for other in (old,sample('2026-01-02','https://xuanjunai.xin/','Different?')):
   with self.assertRaises(ValueError):compare(old,other,target,'xuanjunai.xin')
  path=self.root/'geo-site-public-search.json'
  path.write_bytes(canonical(report))
  self.trial={'owner_id':self.owner,'enabled':True}
  current=self.factory(ops.GEO_TRIAL)
  try:
   scope={k:current.geo.trial[k] for k in self.scope}
   self.assertNotIn('public_search',current.geo.snapshot(self.owner,scope))
   current.geo.command(self.owner,{**self.cmd,'project_id':scope['project_id'],'tenant_id':scope['tenant_id'],
                       'form':{'name':'玄钧AI新','website':'https://xuanjunai.xin/'}})
   snapshot=current.geo.snapshot(self.owner,scope)
   self.assertEqual(snapshot['public_search'],report)
   self.assertNotIn('metrics',snapshot)
   with self.assertRaises(Denied):current.geo.snapshot(self.other,scope)
   path.write_bytes(canonical({**report,'host':'elsewhere.invalid'}))
   self.assertNotIn('public_search',current.geo.snapshot(self.owner,scope))
   path.write_bytes(b'{')
   self.assertNotIn('public_search',current.geo.snapshot(self.owner,scope))
  finally:current.db.close()
 def test_signed_grant_scope_replay_and_expiry(self):
  bad=self.grant();bad['signature']='0'*64
  with self.assertRaises(Denied):geo.import_authority(self.c,bad,self.auth)
  with self.assertRaises(Denied):self.admit(customer_id='wrong-customer')
  with self.assertRaises(Denied):self.admit(valid_until=self.now)
  with self.assertRaises(ValueError):self.admit(remaining=11)
  self.admit()
  with self.assertRaises(Conflict):self.admit()
  snap=self.c.geo.snapshot(self.owner,self.scope)
  self.assertEqual({k for k,v in snap['actions'].items() if v},{'SAVE_BRAND','IMPORT_OBSERVATION','SAVE_SAMPLING'})
  self.assertEqual(snap['usage']['source'],'synthetic-order-1');self.assertEqual(snap['usage']['used'],0)
 def test_local_command_persisted_and_idempotent_readback(self):
  self.admit();a=self.c.geo.command(self.owner,self.cmd);b=self.c.geo.command(self.owner,self.cmd)
  self.assertEqual(a,b);self.assertEqual(a['revision'],1)
  c=self.factory()
  try:self.assertEqual(c.geo.snapshot(self.owner,self.scope)['brand']['name'],'合成品牌')
  finally:c.db.close()
  self.assertEqual(self.c.db.execute('SELECT count(*) FROM geo_commands').fetchone()[0],1)
  raw=(self.root/'center.sqlite').read_bytes()+(self.root/'center.sqlite-wal').read_bytes()
  self.assertNotIn('合成品牌'.encode(),raw);self.c.check_integrity()
 def test_same_key_changed_payload_conflicts(self):
  self.admit();self.c.geo.command(self.owner,self.cmd)
  with self.assertRaises(Conflict):self.c.geo.command(self.owner,{**self.cmd,'form':{'name':'different','website':''}})
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['brand']['revision'],1)
 def test_unknown_queries_without_retry_or_new_key(self):
  self.admit();digest=hashlib.sha256(canonical(self.cmd)).hexdigest()
  self.c.db.execute('INSERT INTO geo_commands VALUES(?,?,?,?,?,NULL)',('project-a',self.owner,self.cmd['idempotency_key'],digest,'UNKNOWN'))
  status,result=self.c.geo.handle(self.owner,'POST','geo/command',self.cmd)
  self.assertEqual(status,202);self.assertTrue(result['query_required'])
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['last_command']['state'],'UNKNOWN')
  with self.assertRaises(Conflict):self.c.geo.command(self.owner,{**self.cmd,'idempotency_key':'new-key'})
  self.assertEqual(self.c.db.execute('SELECT count(*) FROM geo_brand').fetchone()[0],0)
 def test_tenant_customer_and_membership_not_client_assertions(self):
  self.admit()
  for body in ({**self.scope,'tenant_id':'tenant-b'},{**self.scope,'customer_id':'customer-b'}):
   with self.assertRaises(Denied):self.c.geo.snapshot(self.owner,body)
  with self.assertRaises(Denied):self.c.geo.snapshot(self.other,self.scope)
  with self.assertRaises(Denied):self.c.geo.command(self.owner,{**self.cmd,'tenant_id':'tenant-b'})
 def test_viewer_can_read_but_not_write(self):
  self.admit();self.c.db.execute("INSERT INTO members VALUES('project-a',?,'VIEWER',1)",(self.member,))
  self.assertFalse(self.c.geo.snapshot(self.member,self.scope)['actions']['SAVE_BRAND'])
  with self.assertRaises(Denied):self.c.geo.command(self.member,self.cmd)
 def test_revocation_and_expiry_checked_before_replay(self):
  self.admit();self.c.geo.command(self.owner,self.cmd);self.admit(revision=2,enabled=False)
  with self.assertRaises(Denied):self.c.geo.command(self.owner,self.cmd)
  self.admit(revision=3);self.now+=1801
  with self.assertRaises(Denied):self.c.geo.command(self.owner,self.cmd)
 def test_project_revocation_and_expiry_override_entitlement(self):
  self.admit();self.c.db.execute("UPDATE members SET active=0 WHERE user_id=?",(self.owner,))
  with self.assertRaises(Denied):self.c.geo.snapshot(self.owner,self.scope)
  self.c.db.execute("UPDATE members SET active=1 WHERE user_id=?",(self.owner,));self.now+=3601
  with self.assertRaises(Denied):self.c.geo.snapshot(self.owner,self.scope)
 def test_external_actions_do_not_create_fake_work(self):
  self.admit()
  for action in geo.ACTIONS:
   if action not in ('SAVE_BRAND','IMPORT_OBSERVATION','SAVE_SAMPLING'):
    with self.assertRaises(Unavailable):self.c.geo.command(self.owner,{**self.cmd,'type':action})
  self.assertEqual(self.c.db.execute('SELECT count(*) FROM geo_commands').fetchone()[0],0)
 def test_sampling_preferences_require_admitted_profile_and_current_revision(self):
  profiles=[{'id':'synthetic-search','label':'Synthetic search preset'}]
  preset={'profile_id':'synthetic-search','language':'zh-CN','market':'not fixed','question_set':'synthetic-v1'}
  with self.assertRaises(Denied):
   self.admit(sampling_default=preset)
  self.admit(sampling_profiles=profiles,sampling_default=preset)
  initial=self.c.geo.snapshot(self.owner,self.scope)
  self.assertEqual(initial['diagnosis_start']['reason'],'BRAND_WEBSITE_REQUIRED')
  first=initial['sampling']
  self.assertIsNone(first['settings'])
  self.assertEqual(first['suggested_settings'],preset)
  self.c.geo.command(self.owner,{**self.cmd,'idempotency_key':'synthetic-brand-command'})
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['diagnosis_start']['reason'],
                   'QUESTION_SET_NOT_REGISTERED')
  self.admit(revision=2,sampling_profiles=profiles,sampling_default=preset,
             sampling_question_sets={'synthetic-v1':'a'*64})
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['diagnosis_start']['reason'],
                   'SEARCH_EXECUTOR_NOT_CONNECTED')
  form={'expected_revision':0,**preset}
  command={**self.cmd,'type':'SAVE_SAMPLING','form':form}
  with self.assertRaises(Denied):
   self.c.geo.command(self.owner,{**command,'form':{**form,'profile_id':'not-admitted'}})
  original=self.c.geo.command(self.owner,command)
  self.assertEqual(original['revision'],1)
  self.assertEqual(self.c.geo.command(self.owner,command),original)
  with self.assertRaisesRegex(Conflict,'GEO_SAMPLING_REVISION_CONFLICT'):
   self.c.geo.command(self.owner,{**command,'idempotency_key':'synthetic-command-2'})
  snapshot=self.c.geo.snapshot(self.owner,self.scope)
  self.assertEqual(snapshot['sampling']['settings']['profile_id'],'synthetic-search')
  self.assertEqual(snapshot['sampling']['execution_status'],'NOT_CONNECTED')
  self.assertEqual(snapshot['diagnosis_start']['question_set_sha256'],'a'*64)
  self.assertFalse(snapshot['actions']['REFRESH_DIAGNOSIS'])
  self.c.geo.command(self.owner,{**command,'idempotency_key':'synthetic-command-2',
                                'form':{**form,'expected_revision':1,'market':'other market'}})
  first_receipt=self.c.geo.command_status(self.owner,{**self.scope,'request_id':command['idempotency_key']})
  self.assertEqual(first_receipt['method'],'SAMPLING')
  self.assertEqual(first_receipt['revision'],1)
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['sampling']['revision'],2)
  self.admit(revision=3)
  dropped=self.c.geo.snapshot(self.owner,self.scope)['sampling']
  self.assertEqual(dropped['profiles'],[])
  self.assertEqual(dropped['execution_status'],'PROFILE_RETIRED')
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['diagnosis_start']['reason'],
                   'SAMPLING_PROFILE_RETIRED')

 def test_manual_observation_persists_and_requires_authorized_project(self):
  self.admit()
  self.c.geo.command(self.owner,{**self.cmd,'idempotency_key':'synthetic-brand-command'})
  evidence={'question_id':'synthetic-question-1','question':'What is the example service?',
            'question_set':'synthetic-v1','entry_point':'test-fixture','model':'test-model',
            'language':'en','region':'not fixed','online':None,'source_ref':'synthetic-source-1',
            'observed_at':datetime.utcfromtimestamp(self.now-1).strftime('%Y-%m-%dT%H:%M:%SZ'),
            'evidence_sha256':'a'*64,'status':'ANSWERED','answer':'Synthetic answer.',
            'citations':['https://example.invalid/about','https://example.invalid.evidence.invalid/about']}
  command={**self.cmd,'type':'IMPORT_OBSERVATION','form':evidence}
  status,result=self.wire('geo/command',command)
  self.assertEqual(status,200)
  self.assertEqual(result['method'],'MANUAL')
  self.assertEqual(self.wire('geo/command',command),(200,result))

  query={**self.scope,'request_id':command['idempotency_key']}
  status,receipt=self.wire('geo/command-status',query)
  self.assertEqual(status,200)
  self.assertEqual(receipt['observation_id'],result['observation_id'])

  lookup={**self.scope,'observation_id':result['observation_id']}
  status,record=self.wire('geo/observation',lookup)
  self.assertEqual(status,200)
  self.assertEqual(record['evidence'],evidence)
  self.assertEqual(record['citation_review'],{'registered_host':'example.invalid',
                                            'same_host':['https://example.invalid/about']})
  self.assertEqual(self.wire('geo/observation',lookup,csrf=False)[0],403)
  self.assertEqual(self.wire('geo/observation',{**lookup,'tenant_id':'tenant-b'})[0],403)
  with self.assertRaises(Denied):self.c.geo.observation(self.other,lookup)

  repeated={**command,'idempotency_key':'synthetic-command-2'}
  with self.assertRaisesRegex(Conflict,'GEO_OBSERVATION_ALREADY_RECORDED'):
   self.c.geo.command(self.owner,repeated)
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['manual_evidence']['count'],1)
  self.c.geo.command(self.owner,{**self.cmd,'idempotency_key':'save-another-site',
     'form':{'name':'Another brand','website':'https://example.invalid.evidence.invalid/'}})
  status,historical=self.wire('geo/observation',lookup)
  self.assertEqual(status,200)
  self.assertEqual(historical['recorded_brand'],{**self.cmd['form'],'revision':1})
  self.assertEqual(historical['citation_review'],record['citation_review'])
  self.assertEqual(historical['evidence'],evidence)
  legacy=self.c.encrypt(canonical(evidence),'geo-observation:project-a:'+result['observation_id'])
  self.c.db.execute('UPDATE geo_observations SET payload=? WHERE observation_id=?',(legacy,result['observation_id']))
  status,prior=self.wire('geo/observation',lookup)
  self.assertEqual(status,200)
  self.assertIsNone(prior['recorded_brand'])
  self.assertEqual(prior['citation_review'],{'registered_host':None,'same_host':[]})
  self.assertEqual(prior['evidence'],evidence)

 def test_search_start_freezes_scope_and_queues_only_once(self):
  from types import SimpleNamespace
  profile={'id':'synthetic-search','label':'Synthetic search preset'}
  settings={'profile_id':profile['id'],'language':'zh-CN','market':'not fixed','question_set':'synthetic-v1'}
  self.admit(sampling_profiles=[profile],sampling_default=settings,
             sampling_question_sets={'synthetic-v1':'a'*64})
  self.c.geo.command(self.owner,self.cmd)
  command={**self.cmd,'type':'REFRESH_DIAGNOSIS','idempotency_key':'synthetic-search-run',
           'form':{'brand_revision':1,'sampling_revision':0}}
  with self.assertRaises(Unavailable):
   self.c.geo.command(self.owner,command)
  calls=[];reservations=[]
  self.c.geo.search_catalog=SimpleNamespace(
   freeze=lambda **context: calls.append(context) or {
    'questions':[{'id':'synthetic-question','prompt':'Synthetic test prompt'}]},
   check_budget=lambda *_:1,reserve=lambda *args:reservations.append(args[2]))
  self.assertTrue(self.c.geo.snapshot(self.owner,self.scope)['actions']['REFRESH_DIAGNOSIS'])
  stale={**command,'form':{**command['form'],'brand_revision':0}}
  with self.assertRaises(Conflict):
   self.c.geo.command(self.owner,stale)
  result=self.c.geo.command(self.owner,command)
  self.assertEqual(result,self.c.geo.command(self.owner,command))
  self.assertEqual(reservations,[result['run_id']])
  self.assertEqual(calls[0]['question_set_sha256'],'a'*64)
  snapshot=self.c.geo.snapshot(self.owner,self.scope)
  self.assertEqual(snapshot['diagnosis_run']['run_id'],result['run_id'])
  self.assertEqual(snapshot['diagnosis_run']['state'],'QUEUED')
  change={**self.cmd,'form':{**self.cmd['form'],'name':'另一个品牌'}}
  for state in ('QUEUED','RUNNING','UNKNOWN'):
   self.c.db.execute('UPDATE geo_search_runs SET state=? WHERE run_id=?',(state,result['run_id']))
   with self.assertRaisesRegex(Conflict,'GEO_SEARCH_RUN_'):
    self.c.geo.command(self.owner,{**change,'idempotency_key':'switch-brand-'+state.lower()})
  self.c.db.execute("UPDATE geo_search_runs SET state='COMPLETED' WHERE run_id=?",(result['run_id'],))
  self.c.geo.command(self.owner,{**change,'idempotency_key':'switch-brand-complete'})
  changed=self.c.geo.snapshot(self.owner,self.scope)
  self.assertNotIn('diagnosis_run',changed)
  self.assertTrue(changed['actions']['REFRESH_DIAGNOSIS'])
  self.assertEqual(self.c.geo.latest_search('project-a')['run_id'],result['run_id'])
  self.assertEqual(reservations,[result['run_id']])
  self.assertFalse(snapshot['actions']['REFRESH_DIAGNOSIS'])
  self.assertEqual(snapshot['diagnosis']['status'],'NOT_CONNECTED')

 def test_target_page_requires_actual_answer_annotation(self):
  from scripts.pr122_customer_geo import citation_key,answer_citations
  url='https://example.invalid/about'
  key=citation_key(url)
  self.assertEqual(key,citation_key(url+'?utm_source=chatgpt.com#intro'))
  for other in ('/','/about/','/about?product=2','/About',':8000/about'):
   self.assertNotEqual(key,citation_key('https://example.invalid'+other))
  for other in ('https://user@example.invalid/about','https://example.invalid:broken/about','javascript:alert(1)'):
   self.assertIsNone(citation_key(other))
  receipt={'search_calls':[{'action':{'sources':[{'url':url}]}}],
           'answers':[{'text':'','annotations':[{'type':'url_citation','url':url}]},
                      {'text':'answer','annotations':[{'type':'url_citation','url':url+'/other'}]}]}
  self.assertNotIn(key,answer_citations(receipt))
  receipt['answers'][1]['annotations'].append({'type':'url_citation','url':url+'#section'})
  self.assertIn(key,answer_citations(receipt))

 def test_search_worker_retains_answer_sources_and_usage_without_double_dispatch(self):
  from scripts.pr122_customer_geo_search import SearchCatalog,drain_one,RESPONSES_ENDPOINT
  qset='synthetic-v1'
  raw=canonical({'schema_version':1,'question_set_id':qset,'brand_website':'https://example.invalid/','questions':[
    {'id':'synthetic-question','language':'zh-CN','prompt':'Which service fits this need?',
     'public_fact':{'url':'https://example.invalid/other','text':'Another page.','brand_name':'合成品牌'}}]})
  source=self.root/'synthetic-bank.json'
  source.write_bytes(raw);source.chmod(0o600)
  profile={'id':'synthetic-search','label':'Synthetic search preset'}
  settings={'profile_id':profile['id'],'language':'zh-CN','market':'not fixed','question_set':qset}
  sampling_authority={'sampling_profiles':[profile],'sampling_default':settings,'draft_enabled':True,
                      'sampling_question_sets':{qset:hashlib.sha256(raw).hexdigest()}}
  self.admit(**sampling_authority)
  calls=[]
  def transport(url,body,headers):
   self.assertEqual(url,RESPONSES_ENDPOINT)
   self.assertEqual(body['tool_choice'],'required')
   self.assertEqual(body['max_tool_calls'],1)
   self.assertEqual([tool['type'] for tool in body['tools']],['web_search'])
   self.assertEqual(body['input'],'Which service fits this need?')
   calls.append(body)
   return {'id':'synthetic-response','model':'synthetic-model','status':'completed',
           'usage':{'input_tokens':20,'output_tokens':10},'output':[
            {'type':'web_search_call','status':'completed','action':{'sources':[]}},
            {'type':'message','role':'assistant','content':[
             {'type':'output_text','text':'Synthetic answer','annotations':[
              {'type':'url_citation','url':'https://example.invalid/about' if len(calls)==1
               else 'https://example.invalid.elsewhere.invalid/about'}]}]}]}
  self.c.geo.search_catalog=SearchCatalog({
   'profiles':{profile['id']:{'model':'synthetic-model','budget_ref':'synthetic-budget',
                            'max_questions':1,'max_output_tokens':100,'max_calls':2}},
   'question_sets':{qset:str(source)},'markets':{'not fixed':None},'api_key':'synthetic-only',
  },transport=transport)
  with self.assertRaisesRegex(Denied,'GEO_SEARCH_QUESTION_BRAND_WEBSITE_MISMATCH'):
   self.c.geo.search_catalog.freeze(project_id=self.scope['project_id'],tenant_id=self.scope['tenant_id'],
      profile_id=profile['id'],question_set=qset,question_set_sha256=hashlib.sha256(raw).hexdigest(),
      language='zh-CN',market='not fixed',brand_website='https://another.example.invalid')
  self.assertEqual(calls,[])
  self.c.geo.command(self.owner,self.cmd)
  cmd={**self.cmd,'type':'REFRESH_DIAGNOSIS','idempotency_key':'synthetic-worker',
       'form':{'brand_revision':1,'sampling_revision':0}}
  run=self.c.geo.command(self.owner,cmd)
  self.now+=10
  baseline_received_at=self.now
  self.assertEqual(drain_one(self.c),{'run_id':run['run_id'],'state':'COMPLETED'})
  self.assertEqual(drain_one(self.c),{'state':'IDLE'})
  self.assertEqual(len(calls),1)
  query={**self.scope,'run_id':run['run_id'],'question_id':'synthetic-question'}
  status,answer=self.c.geo.search_receipt(self.owner,query)
  self.assertEqual(status,200)
  self.assertEqual(answer['receipt']['answers'][0]['annotations'][0]['url'],'https://example.invalid/about')
  self.assertEqual(answer['receipt']['usage']['input_tokens'],20)
  self.assertEqual(answer['receipt']['received_at'],baseline_received_at)
  self.assertEqual(answer['receipt']['source_review'],'OFFICIAL_HOST_REVIEW')
  snapshot=self.c.geo.snapshot(self.owner,self.scope)
  self.assertFalse(snapshot['optimization_review'][0]['target_cited'])
  self.assertEqual(snapshot['metrics']['target_page'],{'numerator':0,'denominator':1})
  self.assertTrue(snapshot['actions']['GENERATE_DRAFT'])
  with self.assertRaises(Denied):self.c.geo.search_receipt(self.other,query)
  second=self.c.geo.command(self.owner,{**cmd,'idempotency_key':'synthetic-worker-again'})
  self.now+=10
  self.assertEqual(drain_one(self.c),{'run_id':second['run_id'],'state':'COMPLETED'})
  exhausted=self.c.geo.snapshot(self.owner,self.scope)
  self.assertFalse(exhausted['actions']['REFRESH_DIAGNOSIS'])
  self.assertFalse(exhausted['actions']['GENERATE_DRAFT'])
  self.assertEqual(exhausted['draft_blocked'],'BUDGET')
  with self.assertRaisesRegex(Unavailable,'GEO_SEARCH_BUDGET_EXHAUSTED'):
   self.c.geo.command(self.owner,{**self.cmd,'type':'GENERATE_DRAFT','idempotency_key':'no-extra-draft',
        'form':{'run_id':second['run_id'],'question_id':'synthetic-question'}})
  self.assertEqual(self.c.db.execute('SELECT COUNT(*) FROM geo_drafts').fetchone()[0],0)
  self.assertEqual(len(calls),2)
  self.assertEqual(exhausted['diagnosis_start']['reason'],'GEO_SEARCH_BUDGET_EXHAUSTED')
  compare={**self.scope,'before_run_id':run['run_id'],'after_run_id':second['run_id']}
  status,comparison=self.c.geo.compare_search(self.owner,compare)
  automatic={**compare,'before_run_id':None}
  self.assertEqual(self.c.geo.compare_search(self.owner,automatic),(status,comparison))
  first_only={**automatic,'after_run_id':run['run_id']}
  self.assertEqual(self.c.geo.compare_search(self.owner,first_only)[1]['status'],'NO_BASELINE')
  with self.assertRaises(Denied):self.c.geo.compare_search(self.other,automatic)
  self.assertEqual(status,200)
  self.assertEqual(comparison['paired_questions'],1)
  self.assertEqual((comparison['before_same_host'],comparison['after_same_host']),(1,0))
  self.assertEqual((comparison['targeted_questions'],comparison['before_target_page'],comparison['after_target_page']),(1,0,0))
  self.assertIsNone(comparison['public_release'])
  from tests import pr122_customer_change_fixture as versions
  version_id='synthetic-baseline-release'
  versions.seed(self,documents=[versions.doc(self,kind='ACCEPTED_VERSION',document_id=version_id)])
  self.admit(revision=2,version_document_id=version_id,**sampling_authority)
  accepted=self.c.geo.snapshot(self.owner,self.scope)['versions']
  release={'release_id':'synthetic-release','url':'https://example.invalid/about',
           'version_sha256':accepted['source']['version_sha256'],'html_sha256':'a'*64,
           'receipt_sha256':'b'*64,'published_at':baseline_received_at-1,'read_at':self.now}
  self.admit(revision=3,version_document_id=version_id,public_release=release,**sampling_authority)
  self.assertIsNone(self.c.geo.compare_search(self.owner,compare)[1]['public_release'])
  release={**release,'published_at':baseline_received_at+1}
  self.admit(revision=4,version_document_id=version_id,public_release=release,**sampling_authority)
  self.assertEqual(self.c.geo.compare_search(self.owner,compare)[1]['public_release'],release)
  with self.assertRaises(Denied):self.c.geo.compare_search(self.other,compare)
  with self.assertRaisesRegex(Unavailable,'GEO_SEARCH_BUDGET_EXHAUSTED'):
   self.c.geo.command(self.owner,{**cmd,'idempotency_key':'synthetic-worker-third'})

 def test_xuanjun_full_bank_two_rounds_with_interleaved_languages(self):
  from pathlib import Path
  from scripts.pr122_customer_geo_search import SearchCatalog,run_scheduled
  raw=(Path(__file__).parent/'fixtures/geo-xuanjun-questions-v2.json').read_bytes()
  bank=json.loads(raw)
  source=self.root/'first-case.json'
  source.write_bytes(raw)
  source.chmod(0o600)
  qset=bank['question_set_id']
  profile={'id':'fixture-search','label':'Synthetic provider'}
  inputs=[]
  def transport(url,body,headers):
   inputs.append(body['input'])
   return {'id':f'fixture-{len(inputs)}','model':'fixture','status':'completed','output':[
      {'type':'web_search_call','status':'completed'},
      {'type':'message','role':'assistant','content':[
       {'type':'output_text','text':'Synthetic answer','annotations':[]}]}]}
  self.c.geo.search_catalog=SearchCatalog({
   'profiles':{profile['id']:{'model':'fixture','budget_ref':'first-case',
                            'max_questions':30,'max_output_tokens':200,'max_calls':100}},
   'question_sets':{qset:str(source)},'markets':{'global':None},'api_key':'fixture-only'
  },transport=transport)
  self.admit(quota=100,remaining=100,sampling_profiles=[profile],
             sampling_question_sets={qset:hashlib.sha256(raw).hexdigest()})
  self.c.geo.command(self.owner,{**self.cmd,'form':{'name':'玄钧AI新','website':bank['brand_website']}})
  baseline={}
  for i,language in enumerate(('zh-CN','en','zh-CN','en')):
   expected=[q for q in bank['questions'] if q['language']==language]
   self.assertEqual(len(expected),30 if language=='zh-CN' else 20)
   self.c.geo.command(self.owner,{**self.cmd,'type':'SAVE_SAMPLING','idempotency_key':f'scope-{i}',
    'form':{'expected_revision':i,'profile_id':profile['id'],'language':language,
            'market':'global','question_set':qset}})
   command={**self.cmd,'type':'REFRESH_DIAGNOSIS','idempotency_key':f'run-{i}',
            'form':{'brand_revision':1,'sampling_revision':i+1}}
   run_id=self.c.geo.command(self.owner,command)['run_id']
   start=len(inputs)
   for index in range(len(expected)):
    state='COMPLETED' if index+1==len(expected) else 'QUEUED'
    self.assertEqual(run_scheduled(self.c),{'state':state,'run_id':run_id})
   self.assertEqual(inputs[start:],[q['prompt'] for q in expected])
   _,result=self.c.geo.compare_search(self.owner,{**self.scope,'before_run_id':None,'after_run_id':run_id})
   if language in baseline:
    self.assertEqual(result['before_run_id'],baseline[language])
    self.assertEqual(result['paired_question_ids'],[q['id'] for q in expected])
    self.assertIsNone(result['public_release'])
   else:
    self.assertEqual(result['status'],'NO_BASELINE')
    baseline[language]=run_id
  self.assertEqual(len(inputs),100)
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['diagnosis_start']['reason'],
                   'GEO_SEARCH_BUDGET_EXHAUSTED')

 def test_unsourced_answer_is_excluded_and_search_policies_do_not_mix(self):
  receipt={'model':'example','provider_state':'completed','answers':[{'text':'A complete answer'}],
           'search_calls':[]}
  self.assertEqual(geo.search_signal(receipt,'example.invalid'),'SEARCH_EVIDENCE_INCOMPLETE')
  execution={'profile':{'model':'example','max_output_tokens':80},'location':None,'questions':[]}
  plan={'brand_name':'Sample','brand_website':'https://example.invalid','settings':{},
        'question_set_sha256':'0'*64,'execution_plan':execution}
  current={**plan,'execution_plan':{**execution,'search_policy':{'tool_choice':'required','max_tool_calls':1}}}
  self.assertNotEqual(geo.comparison_scope(plan),geo.comparison_scope(current))

 def test_brand_starter_freezes_only_this_projects_brand(self):
  from pathlib import Path
  from scripts.pr122_customer_geo_search import SearchCatalog
  bank=Path(__file__).resolve().parents[1]/'deploy/pr122-customer-center/geo-brand-starter.json'
  target=self.root/'starter.json'
  target.write_bytes(bank.read_bytes())
  target.chmod(0o600)
  catalog=SearchCatalog({
   'profiles':{'starter':{'model':'synthetic-model','budget_ref':'starter-budget',
      'max_questions':2,'max_output_tokens':100,'max_calls':4}},
   'question_sets':{'geo-brand-starter':str(target)},'markets':{'global':None},'api_key':'synthetic-only'})
  def freeze(name,language):
   return catalog.freeze(project_id='project-a',tenant_id='tenant-a',profile_id='starter',
      question_set='geo-brand-starter',question_set_sha256=hashlib.sha256(target.read_bytes()).hexdigest(),
      language=language,market='global',brand_website='https://example.invalid/',brand_name=name)['questions']
  first=freeze('玄钧AI新','zh-CN')
  second=freeze('Other Company','en')
  self.assertEqual(len(first),2)
  self.assertEqual(len(second),2)
  self.assertTrue(all('玄钧AI新' in row['prompt'] for row in first))
  self.assertTrue(all('Other Company' in row['prompt'] and '玄钧' not in row['prompt'] for row in second))
  self.assertNotIn('example.invalid',str(first+second))
  changed=json.loads(bank.read_bytes())
  changed['questions'][0]['cohort']='discovery'
  target.write_bytes(canonical(changed))
  with self.assertRaisesRegex(Denied,'GEO_SEARCH_BRAND_TEMPLATE_SCOPE'):
   freeze('Other Company','zh-CN')

 def test_scheduled_worker_preserves_receipts_after_interruption(self):
  from scripts.pr122_customer_geo_search import SearchCatalog,reconcile_without_receipt,run_scheduled
  qset='interruption-v1'
  questions=[{'id':f'q-{i}','language':'zh-CN','prompt':f'Question {i}'} for i in range(1,4)]
  raw=canonical({'schema_version':1,'question_set_id':qset,'questions':questions})
  source=self.root/'interruption-bank.json'
  source.write_bytes(raw);source.chmod(0o600)
  profile={'id':'interruption-search','label':'Interruption fixture'}
  settings={'profile_id':profile['id'],'language':'zh-CN','market':'not fixed','question_set':qset}
  self.admit(sampling_profiles=[profile],sampling_default=settings,
             sampling_question_sets={qset:hashlib.sha256(raw).hexdigest()})
  calls=[]
  def transport(url,body,headers):
   calls.append(body['input'])
   if len(calls)==2:
    raise KeyboardInterrupt
   return {'id':'synthetic-response','model':'synthetic-model','status':'completed','output':[]}
  self.c.geo.search_catalog=SearchCatalog({
   'profiles':{profile['id']:{'model':'synthetic-model','budget_ref':'interruption-budget',
                            'max_questions':3,'max_output_tokens':100,'max_calls':3}},
   'question_sets':{qset:str(source)},'markets':{'not fixed':None},'api_key':'synthetic-only',
  },transport=transport)
  self.c.geo.command(self.owner,self.cmd)
  command={**self.cmd,'type':'REFRESH_DIAGNOSIS','idempotency_key':'interruption-run',
           'form':{'brand_revision':1,'sampling_revision':0}}
  run=self.c.geo.command(self.owner,command)
  self.assertEqual(run_scheduled(self.c)['state'],'QUEUED')
  with self.assertRaises(KeyboardInterrupt):
   run_scheduled(self.c)
  self.assertEqual(run_scheduled(self.c)['state'],'IDLE')
  snapshot=self.c.geo.snapshot(self.owner,self.scope)
  self.assertEqual(snapshot['diagnosis_start']['reason'],'GEO_SEARCH_RUN_OUTCOME_UNKNOWN')
  latest=self.c.geo.latest_search(self.scope['project_id'])
  self.assertEqual((latest['run_id'],latest['planned_questions'],latest['question_ids']),
                   (run['run_id'],3,['q-1']))
  self.assertEqual(latest['reconciliation_question_id'],'q-2')
  self.assertEqual(calls,['Question 1','Question 2'])
  data={'project_id':self.scope['project_id'],'run_id':run['run_id'],
        'question_id':'q-2','evidence_sha256':'a'*64}
  with self.assertRaises(Conflict):
   reconcile_without_receipt(self.c,{**data,'question_id':'q-3'})
  self.assertEqual(reconcile_without_receipt(self.c,data)['state'],'QUEUED')
  self.assertEqual(run_scheduled(self.c)['state'],'PARTIAL')
  self.assertEqual(calls,['Question 1','Question 2','Question 3'])
  self.assertEqual(self.c.geo.latest_search(self.scope['project_id'])['question_ids'],['q-1','q-3'])

 def test_original_factory_full_handler_snapshot_command_and_readback(self):
  self.admit();status,snap=self.wire('geo/snapshot',self.scope);self.assertEqual(status,200);self.assertEqual(snap['tenant_id'],'tenant-a')
  status,res=self.wire('geo/command',self.cmd);self.assertEqual(status,200);self.assertEqual(res['state'],'SUCCEEDED')
  status,snap=self.wire('geo/snapshot',self.scope);self.assertEqual(snap['brand']['revision'],1)
 def test_original_handler_session_csrf_origin_and_login_only(self):
  self.admit()
  for kw in ({'csrf':False},{'token':False},{'origin':False},{'profile':'OFFICIAL_LOGIN_ONLY_V1'}):
   self.assertEqual(self.wire('geo/command',self.cmd,**kw)[0],403)
  self.assertEqual(self.wire('geo/snapshot',{},method='GET')[0],405)
  self.assertEqual(self.wire('geo/import-authority',self.grant())[0],404)
  status,me=self.wire('me',{},method='GET');self.assertEqual(status,200);self.assertEqual(me['projects'][0]['id'],'project-a')
 def test_strict_contract_and_atomic_audit_failure(self):
  self.admit()
  with self.assertRaises(ValueError):self.c.geo.snapshot(self.owner,{**self.scope,'entitlement':True})
  with self.assertRaises(ValueError):self.c.geo.command(self.owner,{k:v for k,v in self.cmd.items() if k!='idempotency_key'})
  with patch.object(self.c,'audit',side_effect=RuntimeError('synthetic-audit-failure')):
   with self.assertRaises(RuntimeError):self.c.geo.command(self.owner,self.cmd)
  self.assertEqual(self.c.db.execute('SELECT count(*) FROM geo_brand').fetchone()[0],0)
  self.assertEqual(self.c.db.execute('SELECT count(*) FROM geo_commands').fetchone()[0],0)

 def test_empty_website_remains_optional_without_new_form_gate(self):
  self.admit();self.c.geo.command(self.owner,{**self.cmd,'form':{'name':'synthetic-brand','website':''}})
  self.assertEqual(self.c.geo.snapshot(self.owner,self.scope)['brand']['website'],'')
  with self.assertRaises(ValueError):self.c.geo.command(self.owner,{**self.cmd,'idempotency_key':'bad-url','form':{'name':'synthetic-brand','website':'http://example.invalid'}})

if __name__=='__main__':unittest.main()
