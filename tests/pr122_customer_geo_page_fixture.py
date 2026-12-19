"""TEST ONLY: original temporary Center and original HTTP handler over stdio.
No socket, live DB, credentials, source material, provider or production command.
"""
import hashlib,json,sys
from tests.test_pr122_customer_geo_versions import VersionTests
from tests.pr122_customer_change_fixture import PAGE_SHA
from tests.test_pr122_customer_geo import Wire
from scripts import pr122_customer_http as http,pr122_customer_ops as ops
from scripts.pr122_customer_core import canonical
from scripts.pr122_customer_geo_search import SearchCatalog,drain_one,drain_draft

fixture=VersionTests('test_original_import_factory_http_snapshot_hit_without_new_ledger')
deployment=ops.LOGIN_GEO if '--account-geo' in sys.argv else ops.FULL
fixture.setUp()
fixture.seed();fixture.admit(version_document_id=fixture.document_id)
revision=1
catalog=None

def synthetic_response(url,body,headers):
 if 'instructions' in body:
  assert json.loads(body['input'])['official_text']=='Example service public description.'
  return {'id':'synthetic-draft','status':'completed','output':[{'type':'message','role':'assistant',
          'content':[{'type':'output_text','text':'Draft for review from the supplied source.'}]}]}
 assert body['input']=='Which official page explains the example service?'
 return {'id':'synthetic-browser-search','model':'synthetic-search-model','status':'completed',
         'usage':{'input_tokens':20,'output_tokens':12},'output':[
          {'type':'web_search_call','status':'completed','action':{'sources':[]}},
          {'type':'message','role':'assistant','content':[
           {'type':'output_text','text':'The example service is described on its official about page.',
            'annotations':[{'type':'url_citation','url':'https://example.invalid/about',
                            'title':'Example about'}]}]}]}

def factory():
 center=fixture.factory(deployment)
 center.geo.search_catalog=catalog
 return center

def reply(data):
 print(json.dumps(data),flush=True)

try:
 reply({'ready':True,'csrf':fixture.users['owner']['csrf'],'scope':fixture.scope})
 for line in sys.stdin:
  command=json.loads(line)
  if command.get('control')=='disable-entitlement':
   revision+=1;fixture.admit(revision=revision,enabled=False,version_document_id=fixture.document_id)
   reply({'controlled':'synthetic-only'});continue
  if command.get('control')=='stats':
   row=fixture.c.db.execute('SELECT revision FROM geo_brand WHERE project=?',('project-a',)).fetchone()
   reply({'brand_revision':row[0] if row else 0,'commands':fixture.c.db.execute('SELECT count(*) FROM geo_commands').fetchone()[0]});continue
  if command.get('control')=='enable-search-fixture':
   revision+=1
   qset='synthetic-v1'
   bank=canonical({'schema_version':1,'question_set_id':qset,'brand_website':'https://example.invalid/','questions':[
    {'id':'synthetic-search-question','language':'zh-CN','prompt':'Which official page explains the example service?',
     'public_fact':{'brand_name':'隔离品牌','url':'https://example.invalid/about','text':'Example service public description.'}}]})
   source=fixture.root/'geo-browser-bank.json'
   source.write_bytes(bank);source.chmod(0o600)
   profile={'id':'synthetic-search','label':'隔离搜索方案'}
   draft_scope=dict(version_document_id=fixture.document_id,sampling_profiles=[profile],draft_enabled=True,
                    site_check_url='https://example.invalid/',
                    sampling_default={'profile_id':profile['id'],'market':'not fixed','language':'zh-CN','question_set':qset},
                    question_set_labels={qset:'隔离品牌核验题库'},
                    sampling_question_sets={qset:hashlib.sha256(bank).hexdigest()})
   fixture.admit(revision=revision,**draft_scope)
   catalog=SearchCatalog({
    'profiles':{profile['id']:{'model':'synthetic-search-model','budget_ref':'synthetic-browser-budget',
                             'max_questions':1,'max_calls':3,'max_output_tokens':100}},
    'question_sets':{qset:str(source)},'markets':{'not fixed':None},'api_key':'synthetic-only',
   },transport=synthetic_response)
   fixture.c.geo.search_catalog=catalog
   reply({'controlled':'synthetic-search-enabled'});continue
  if command.get('control')=='check-site':
   from scripts.pr122_customer_geo_site import check_next_site,inspect_page
   def site(url):
    assert url=='https://example.invalid/'
    return {'http_status':200,**inspect_page(url,b'<link rel="canonical" href="/"><body>Example</body>')}
   reply(check_next_site(fixture.c,site));continue
  if command.get('control')=='review-count':
   count=fixture.c.db.execute("SELECT count(*) FROM change_events WHERE project=? AND kind='REQUEST'",('project-a',)).fetchone()[0]
   reply({'requests':count});continue
  if command.get('control') in ('bind-preview','replace-preview','revoke-preview'):
   revision+=1
   page='/preview/consumer/' if command['control']=='replace-preview' else '/project/consumer/'
   targets={} if command['control']=='revoke-preview' else {
     'https://example.invalid/about':{'page':page,'page_sha256':PAGE_SHA}}
   fixture.admit(revision=revision,**draft_scope,review_targets=targets)
   reply({'controlled':'bound'});continue
  if command.get('control')=='drain-draft-fixture':
   reply(drain_draft(fixture.c));continue
  if command.get('control')=='drain-search-fixture':
   reply(drain_one(fixture.c));continue
  options=command['options'];url=command['url']
  if not url.startswith('/customer/center/api/') or '?' in url:raise ValueError('TEST_ROUTE_REQUIRED')
  body=(options.get('body') or '').encode();method=options.get('method','GET')
  headers={'Host':'xuanjunai.xin','Content-Length':str(len(body))}
  headers.update(options.get('headers',{}))
  if method=='POST' and not command.get('browser_session'):
   headers['Origin']='https://xuanjunai.xin'
  if options.get('credentials')=='same-origin' and not command.get('browser_session'):
   headers['Cookie']=http.COOKIE+'='+fixture.users['owner']['token']
  request=(method+' '+url+' HTTP/1.1'+chr(13)+chr(10)+(chr(13)+chr(10)).join(k+': '+v for k,v in headers.items())+chr(13)+chr(10)+chr(13)+chr(10)).encode()+body
  wire=Wire(request)
  http.App(factory,ops.Providers({}),'https://xuanjunai.xin','.',deployment_profile=deployment,
           source_identity=lambda *_:'isolated-geo-browser').handler()(wire,('synthetic',0),object())
  head,raw=wire.output.getvalue().split(bytes([13,10,13,10]),1)
  response={'status':int(head.split(b' ')[1]),'body':json.loads(raw)}
  if command.get('browser_session'):
   for field in head.split(bytes([13,10])):
    if field.lower().startswith(b'set-cookie:'):
     response['set_cookie']=field.split(b':',1)[1].strip().decode('ascii')
  reply(response)
finally:
 fixture.doCleanups()
