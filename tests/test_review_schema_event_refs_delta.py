"""New schema/event-reference seam only; no real signing, review write or execution."""
import contextlib,copy,hashlib,hmac,http.client,importlib.util,io,json,re,sys,unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
R=Path(__file__).resolve().parents[1];C=R/'deploy/tc-review-schema-event-refs-20261205'
sys.path[:0]=[str(R/'tests'),str(R/'scripts'),str(R/'producer-test-assets/deps')]
import test_status_canonical_receipt_delta as fx
from task_supervisor import canonical
from native_development_executor import digest,_execution_request,execution_event
from task_center_mcp_dispatch_host import dispatch_rpc,validate_config
import entry_review_gate as gate
s=importlib.util.spec_from_file_location('review_schema_actual_dev',C/'scripts/task_center_mcp_development.py');dev=importlib.util.module_from_spec(s);s.loader.exec_module(dev)

def validate(schema,value):
    t=schema.get('type')
    if t=='object':
        if type(value) is not dict or not set(schema.get('required',[]))<=set(value):raise ValueError('SCHEMA_REQUIRED')
        props=schema.get('properties',{})
        if schema.get('additionalProperties') is False and not set(value)<=set(props):raise ValueError('SCHEMA_EXTRA')
        for k,v in value.items():
            if k in props:validate(props[k],v)
    elif t=='array':
        if type(value) is not list or len(value)>schema.get('maxItems',999):raise ValueError('SCHEMA_ARRAY')
        for v in value:validate(schema['items'],v)
    elif t=='integer':
        if type(value) is not int:raise ValueError('SCHEMA_INTEGER')
    elif t=='string':
        if type(value) is not str or not schema.get('minLength',0)<=len(value)<=schema.get('maxLength',100000):raise ValueError('SCHEMA_STRING')
        if 'pattern' in schema and re.fullmatch(schema['pattern'],value) is None:raise ValueError('SCHEMA_PATTERN')
    if 'enum' in schema and value not in schema['enum']:raise ValueError('SCHEMA_ENUM')

def strict_object_defaults(schema):
    schema=copy.deepcopy(schema)
    if schema.get('type')=='object':
        schema.setdefault('properties',{});schema['additionalProperties']=False
        schema['properties']={k:strict_object_defaults(v) for k,v in schema['properties'].items()}
    if 'items' in schema:schema['items']=strict_object_defaults(schema['items'])
    return schema

class ReviewSchemaEventRefsDelta(unittest.TestCase):
    def setUp(self):
        self.f=fx.StatusReceiptDelta('runTest');self.f.setUp();self.addCleanup(self.f.doCleanups);f=self.f
        self.files={'module.py':b'x=1'+bytes([10])};f.contract.update(task_id='task-a',spec_sha256='b'*64,checkpoint_sha256='c'*64,target_repository='owner/repo',target_base_sha='f'*40,entry='CHATGPT',allowed_files=['module.py'])
        f.contract['trusted_reviewers']=[dict(issuer='fixture',subject='qa',key_id='QA-KEY',role='QA'),dict(issuer='fixture',subject='security',key_id='SEC-KEY',role='SECURITY')]
        f.candidate.update(contract_sha256=digest(f.contract),files={p:hashlib.sha256(b).hexdigest() for p,b in self.files.items()},target_repository='owner/repo',target_base_sha='f'*40,entry='CHATGPT')
        f.cid=digest(f.candidate);f.eid=execution_event(f.candidate);f.receipt.update(execution_id=f.cid,candidate_sha256=f.cid)
        f.db.execute('PRAGMA query_only=OFF');f.db.execute('DELETE FROM events')
        f.event('candidate-source-existing','DEVELOPMENT_CANDIDATE',f.candidate)
        f.event(f.eid,'DEVELOPMENT_EXECUTION',dict(candidate_sha256=f.cid,receipt=f.receipt))
        f.event(f.eid+':sandbox-result','SANDBOX_RESULT',dict(state='PASSED',receipt=f.receipt,detail=f.detail))
        intent=_execution_request(f.candidate,f.plan);f.event(f.eid+':intent','DEVELOPMENT_EXECUTION_INTENT',intent);f.event(f.eid+':sandbox-intent','SANDBOX_INTENT',dict(request_sha256=digest(intent),test_plan_sha256=f.plan))
        rows=copy.deepcopy(f.host.bindings)
        for b in rows:
            b['contract_sha256']=digest(f.contract)
            if b['phase']=='REVIEWER':b['actions'].append('task_development_review')
        f.host=dev.DevelopmentHost(rows,native_executor=f.host.native_executor)
        f.handler=fx.app.build_handler('/NEVER_OPEN_DB',b'synthetic','tenant-a','fixture',model_master_key=b'synthetic',external_origin='https://status.example.invalid',mcp_auth_store=f.auth,mcp_development_host=f.host)
        f.db.commit();f.db.execute('PRAGMA query_only=ON');f.trace.clear()
        self.bundle=gate.review_bundle(dict(f.contract,code_commit=f.candidate['code_commit']),self.files,[])['bundle_sha256']
    def status(self):
        with patch.object(dev,'ModelControl',side_effect=self.f.model):return self.f.request()
    def listed_review_schema(self):
        f=self.f;f.identity['principal_id']='qa';f.service.principal_id='qa'
        raw=json.dumps({'jsonrpc':'2.0','id':1,'method':'tools/list'}).encode();nl=chr(13)+chr(10)
        request=('POST /mcp HTTP/1.1'+nl+'Host: status.example.invalid'+nl+'Authorization: Bearer synthetic'+nl+'Content-Length: '+str(len(raw))+nl+nl).encode()+raw
        h=f.handler.__new__(f.handler);h.rfile=io.BytesIO(request);h.wfile=io.BytesIO();h.connection=SimpleNamespace(gettimeout=lambda:None,settimeout=lambda n:None);h.client_address=('127.0.0.1',0);h.server=SimpleNamespace();h.close_connection=True
        with patch.object(fx.app,'MCPTaskService',return_value=f.service),patch.object(fx.app,'dispatch_rpc',side_effect=dispatch_rpc),patch('socket.socket',side_effect=AssertionError('NETWORK_FORBIDDEN')),contextlib.redirect_stderr(io.StringIO()):h.handle_one_request()
        response=http.client.HTTPResponse(SimpleNamespace(makefile=lambda *a,**k:io.BytesIO(h.wfile.getvalue())));response.begin();self.assertEqual(response.status,200)
        tools=json.loads(response.read())['result']['tools'];return next(t['inputSchema'] for t in tools if t['name']=='task_development_review')
    def records(self):
        keys={'QA-KEY':b'Q'*32,'SEC-KEY':b'S'*32};records=[]
        for role,name,kid in (('QA','qa','QA-KEY'),('SECURITY','security','SEC-KEY')):
            payload=dict(reviewer={'issuer':'fixture','subject':name},role=role,bundle_sha256=self.bundle,decision='PASS')
            record=dict(schema=1,key_id=kid,record_id=gate.digest(gate.canonical(payload)),payload=payload)
            record['signature']=hmac.new(keys[kid],gate.canonical(record),hashlib.sha256).hexdigest();records.append(record)
        return keys,records
    def test_actual_tools_list_schema_carries_existing_signed_envelopes(self):
        schema=self.listed_review_schema();keys,records=self.records()
        value=dict(task_id='task-a',attempt_id='attempt-a',candidate_event_id='candidate-source-existing',reviewed_event_id='synthetic-review-write-id',reviews=records)
        validate(strict_object_defaults(schema),value)
        old=copy.deepcopy(schema);old['properties']['reviews']['items']={'type':'object'}
        with self.assertRaises(ValueError):validate(strict_object_defaults(old),value)
        self.assertEqual(gate.review_bundle(dict(self.f.contract,code_commit='d'*40),self.files,records,keys)['state'],'ISOLATED_TEST_ELIGIBLE')
        bad=copy.deepcopy(value);bad['reviews'][0]['payload']['extra']='not-allowed'
        with self.assertRaises(ValueError):validate(schema,bad)
        broken=copy.deepcopy(records[0]);broken['signature']='0'*64
        with self.assertRaisesRegex(ValueError,'AUTHORITY_SIGNATURE_INVALID'):gate.authenticated(broken,keys)
    def test_status_reads_candidate_and_no_review_id_is_invented(self):
        status,value=self.status();self.assertEqual(status,200)
        refs=value['canonical_execution_evidence']['event_refs'];self.assertEqual(refs['candidate_event_id'],'candidate-source-existing');self.assertIsNone(refs['reviewed_event_id']);self.assertEqual(refs['review_state'],'NOT_RECORDED');self.assertEqual(refs['review_bundle_sha256'],self.bundle)
    def test_status_only_returns_existing_same_candidate_review_reference(self):
        f=self.f;row=dict(schema=1,task_id='task-a',attempt_id='attempt-a',candidate_event_id='candidate-source-existing',candidate_sha256=f.cid,contract_sha256=digest(f.contract),code_commit='d'*40,files=f.candidate['files'],bundle_sha256=self.bundle,review_record_ids={'QA':'1'*64,'SECURITY':'2'*64})
        f.db.execute('PRAGMA query_only=OFF');f.db.execute('INSERT INTO events VALUES(?,?,?,?,?,?,?,?)',('task-a','attempt-a','existing-reviewed-id','DEVELOPMENT_REVIEWED',2,'TEST_RUN',self.bundle,canonical(row)));f.db.commit();f.db.execute('PRAGMA query_only=ON')
        status,value=self.status();self.assertEqual(status,200);refs=value['canonical_execution_evidence']['event_refs'];self.assertEqual(refs['reviewed_event_id'],'existing-reviewed-id');self.assertEqual(refs['review_state'],'RECORDED')
        f.db.execute('PRAGMA query_only=OFF');row['candidate_event_id']='foreign-candidate';f.db.execute('UPDATE events SET payload_json=? WHERE event_id=?',(canonical(row),'existing-reviewed-id'));f.db.commit();f.db.execute('PRAGMA query_only=ON')
        status,value=self.status();self.assertEqual(status,200);refs=value['canonical_execution_evidence']['event_refs'];self.assertIsNone(refs['reviewed_event_id']);self.assertEqual(refs['code'],'REVIEW_EVENT_BINDING_MISMATCH')

if __name__=='__main__':
    output=io.StringIO();result=unittest.TextTestRunner(stream=output,verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(ReviewSchemaEventRefsDelta))
    D=R.parents[1]/'tc-role-review-support-20261205/schema-event-refs-1355';D.mkdir(exist_ok=True);(D/'result.log').write_text(output.getvalue());print(output.getvalue());sys.exit(0 if result.wasSuccessful() else 1)
