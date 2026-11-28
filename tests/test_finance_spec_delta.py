"""Synthetic SPEC checks; not installed or real run/bill evidence."""
import copy
import unittest
from test_finance_metering_delta import MeteringTests as Base
from task_finance_metering import estimate

class AccountingTests(unittest.TestCase):
    setUp=Base.setUp
    tearDown=Base.tearDown
    provider=Base.provider
    model=Base.model
    role=Base.role
    qualify=Base.qualify
    assigned=Base.assigned
    parsed=Base.parsed
    execute=Base.execute
    def prepare(self):return self.execute(self.parsed({'prompt_tokens':10,'completion_tokens':6,'total_tokens':16}))
    def view(self):return self.control.finance_usage_readback('demo-b')
    def source(self,version='v1',final=True):
        return {'source_event_id':'synthetic-second-call','source_version':version,
          'source_ref':'synthetic-metadata','provider_request_id':'synthetic-provider-2',
          'provider_id':'synthetic-provider','model_id':'fixture','final':final,
          'contract_version':'INPUT_OUTPUT_INCLUSIVE_V1','usage':{'input_tokens':10,'output_tokens':None}}
    def second(self,request):
        self.control.db.execute('UPDATE model_requests SET attempts=2 WHERE request_id=?',(request['request_id'],));self.control.db.commit()
    def observe(self,request,attempt,source):return self.control.observe_finance_usage(request['request_id'],attempt,source)

    def test_conflict_correction_and_replay_preserve_original(self):
        req=self.prepare();initial=self.view()['usage_history'][0]
        source={k:v for k,v in initial.items() if k!='event_id'}
        self.assertEqual(self.observe(req,1,source)[1],'DUPLICATE')
        changed=copy.deepcopy(source);changed['usage']['input_tokens']=999
        self.assertEqual(self.observe(req,1,changed)[1],'CONFLICT')
        self.assertEqual(self.view()['known_totals']['input_tokens']['known_subtotal'],10)
        revised=copy.deepcopy(source);revised.update(source_version='v2',supersedes=initial['event_id'])
        revised['usage']['input_tokens']=12
        self.assertEqual(self.observe(req,1,revised)[1],'RECORDED')
        self.assertEqual(self.observe(req,1,revised)[1],'DUPLICATE')
        view=self.view();self.assertEqual(view['known_totals']['input_tokens']['known_subtotal'],12)
        self.assertEqual(len(view['usage_history']),2)
        self.assertEqual(next(e for e in view['usage_history'] if e['supersedes'])['correction_delta']['input_tokens'],2)
        self.assertEqual(next(e for e in view['usage_history'] if not e['supersedes'])['usage']['input_tokens'],10)
        self.assertEqual(view['conflict_count'],1)

    def test_stream_final_only_and_retry_known_subtotal_unknown_count(self):
        req=self.prepare();self.second(req)
        for version,count,final in [('p1',3,False),('p2',8,False),('final',10,True)]:
            source=self.source(version,final);source['usage']['input_tokens']=count
            self.assertEqual(self.observe(req,2,source)[1],'RECORDED')
            self.assertEqual(self.observe(req,2,source)[1],'DUPLICATE')
            self.assertEqual(self.view()['known_totals']['input_tokens']['known_subtotal'],20 if final else 10)
        view=self.view();self.assertEqual(len(view['resource_attempts']),2)
        self.assertEqual(view['known_totals']['output_tokens']['unknown_count'],1)
        self.assertEqual(view['known_totals']['output_tokens']['known_subtotal'],6)

    def test_not_supported_not_applicable_and_shared_call_unallocated(self):
        req=self.prepare();self.second(req)
        source=self.source();source['usage_states']={'cached_tokens':'NOT_SUPPORTED','cache_write_tokens':'NOT_APPLICABLE'}
        self.observe(req,2,source)
        total=self.view()['known_totals'];self.assertEqual(total['cached_tokens']['not_supported_count'],1)
        self.assertEqual(total['cache_write_tokens']['not_applicable_count'],1)
        self.control.db.execute('UPDATE model_requests SET attempts=3 WHERE request_id=?',(req['request_id'],));self.control.db.commit()
        self.assertEqual(self.observe(req,3,self.source('new-attempt'))[1],'UNALLOCATED')
        self.assertEqual(self.view()['unallocated_count'],1)
        self.assertEqual(self.view()['known_totals']['input_tokens']['known_subtotal'],20)

    def test_free_internal_paid_and_rule_conflict(self):
        self.prepare();self.assertIsNone(self.view()['customer_receivable'])
        for version,mode in [('1','FREE'),('2','INTERNAL'),('3','PAID')]:
            self.authority_source.rule={'rule_id':'synthetic-contract','version':version,'mode':mode,'authorization_ref':'synthetic-approved'}
            self.control.consume_finance_rule('demo-b')
            self.assertEqual(self.view()['customer_receivable'],None if mode=='PAID' else '0')
            self.assertEqual(self.view()['known_totals']['input_tokens']['known_subtotal'],10)
            self.assertIsNone(self.view()['collected'])
        self.authority_source.rule.update(version='4',contract_state='SIGNED',settlement_mode='PER_USE',
          contract_ref='synthetic-contract-ref',currency='CNY',unit='TASK',unit_price='0.105',quantity='1',
          valid_from='0',valid_until='9999999999',source_ref='synthetic-price')
        self.control.consume_finance_rule('demo-b');self.assertEqual(self.view()['customer_receivable'],'0.11')
        self.authority_source.rule['unit_price']='999'
        self.assertEqual(self.control.consume_finance_rule('demo-b')['state'],'CONFLICT')
        self.assertIsNone(self.view()['customer_receivable'])

    def test_estimate_requires_real_version_currency_period_and_decimal(self):
        row={'provider_id':'p','model_id':'m','billing_route':'api','input_tokens':3,'output_tokens':2}
        price={'provider_id':'p','model_id':'m','billing_route':'api','version':'1','currency':'CNY',
          'unit':'TOKEN_INPUT_OUTPUT_INCLUSIVE','valid_from':'0','valid_until':'200','source_ref':'synthetic',
          'input_unit_price':'0.1','output_unit_price':'0.2'}
        self.assertEqual(estimate(row,price,100)['amount'],'0.70000000')
        for key in ('currency','version','valid_until','source_ref'):
            missing=dict(price);missing.pop(key);self.assertIsNone(estimate(row,missing,100))
        self.assertIsNone(estimate(row,dict(price,input_unit_price=0.1),100))
        self.assertIsNone(estimate(row,price,201))
        self.assertEqual(estimate(row,dict(price,currency='USD'),100)['currency'],'USD')

    def test_no_tenant_or_admin_label_grant_and_read_has_no_writes(self):
        self.prepare();before=self.control.db.total_changes;view=self.view()
        self.assertEqual(before,self.control.db.total_changes)
        for name in ('payload_json','result_json','secret_cipher','messages'):self.assertNotIn(name,str(view))
        self.authority_source.allow=False
        with self.assertRaisesRegex(ValueError,'FINANCE_READ_DENIED'):self.view()
        self.authority_source.allow=True;original=self.authority_source.resolve_task_binding
        self.authority_source.resolve_task_binding=lambda ctx,tid:dict(original(ctx,tid),project_id='wrong')
        with self.assertRaisesRegex(ValueError,'FINANCE_BINDING_MISMATCH'):self.view()
        self.authority_source.resolve_task_binding=original;self.gateway.finance_metadata_authority=None
        with self.assertRaisesRegex(ValueError,'FINANCE_AUTHORITY_NOT_CONNECTED'):self.view()
        self.assertEqual(self.control.db.execute("SELECT COUNT(*) FROM role_templates WHERE role_id='finance'").fetchone()[0],0)

    def test_resources_keep_credits_cash_invoice_and_tokens_separate(self):
        req=self.prepare();self.second(req);source=self.source()
        source['resources']={
          'credits':{'value':'3','unit':'WORKBUDDY_CREDIT','source_ref':'synthetic-official-credits'},
          'official_reported_cost':{'value':'0.15','unit':'CASH','currency':'USD','source_ref':'synthetic-provider-bill'},
          'invoice_confirmed_cost':{'value':'1.2','unit':'CASH','currency':'CNY','source_ref':'synthetic-invoice'}}
        self.observe(req,2,source)
        rows=self.view()['resource_attempts'];row=next(r for r in rows if r['attempt_number']==2)
        self.assertEqual(row['credits']['value'],'3')
        self.assertIsNone(row['subscription_tokens'])
        self.assertEqual(row['official_reported_cost']['currency'],'USD')
        self.assertEqual(row['invoice_confirmed_cost']['currency'],'CNY')
        self.assertEqual(row['input_tokens'],10)
        self.assertIsNone(row['estimated_cost'])
        self.assertEqual(self.view()['conversion'],'NONE')

    def test_budget_estimate_excess_is_only_fact_not_stop(self):
        self.authority_source.resolve_task_budget=lambda ctx,scope:{'budget_id':'synthetic-budget','version':'1',
          'amount':'0.01','currency':'CNY','source_ref':'synthetic-budget-source'}
        self.authority_source.resolve_resource_price=lambda ctx,scope,row:{
          'provider_id':row['provider_id'],'model_id':row['model_id'],'billing_route':row['billing_route'],
          'version':'1','currency':'CNY','unit':'TOKEN_INPUT_OUTPUT_INCLUSIVE',
          'valid_from':'0','valid_until':'9999999999','source_ref':'synthetic-price',
          'input_unit_price':'1','output_unit_price':'1'}
        self.control.finance_budget_snapshot('demo-b');self.prepare()
        view=self.view();self.assertEqual(view['estimates_by_currency']['CNY'],'16.00000000')
        self.assertEqual(view['budget_notices'][0]['state'],'EXCEEDED_KNOWN_ESTIMATE')
        self.assertEqual(view['budget_enforcement'],'FACT_ONLY_NO_TASK_GATE')
        self.assertEqual(view['resource_attempts'][0]['estimated_cost']['kind'],'ESTIMATE')
        self.assertIsNone(view['resource_attempts'][0]['official_reported_cost'])

    def test_parent_rollup_authorizes_each_child_and_never_adds_request_summary(self):
        request=self.prepare()
        row=dict(self.control.db.execute('SELECT * FROM model_requests WHERE request_id=?',(request['request_id'],)).fetchone())
        row.update(request_id='synthetic-child-request',task_id='demo-a',attempt_id='synthetic-child-attempt',idempotency_key='synthetic-child-key')
        columns=','.join(row);marks=','.join('?' for _ in row)
        self.control.db.execute('INSERT INTO model_requests('+columns+') VALUES ('+marks+')',tuple(row.values()))
        self.control.db.execute("UPDATE tasks SET parent_task_id='demo-b' WHERE task_id='demo-a'");self.control.db.commit()
        source=self.source();source.update(source_event_id='child-call',provider_request_id='child-provider-call')
        source['usage']={'input_tokens':4,'output_tokens':2}
        self.control.observe_finance_usage(row['request_id'],1,source)
        view=self.view();self.assertEqual(view['known_totals']['input_tokens']['known_subtotal'],14)
        self.assertEqual(len(view['resource_attempts']),2)
        self.assertEqual(view['aggregation_basis'],'UNIQUE_REQUEST_ATTEMPT_NOT_REQUEST_SUMMARIES')
        from task_finance_reader import period_read_only
        self.authority_source.finance_task_scope=lambda ctx,start,until:['demo-b','demo-a','demo-b']
        summary=period_read_only(self.control.db,self.control.context,self.authority_source,0,9999999999)
        self.assertEqual(summary['resource_groups'][0]['attempt_count'],2)
        self.assertEqual(summary['resource_groups'][0]['usage']['input_tokens']['known_subtotal'],14)
        original=self.authority_source.resolve_task_binding
        self.authority_source.resolve_task_binding=lambda ctx,tid:dict(original(ctx,tid),customer_id='other' if tid=='demo-a' else 'synthetic-customer')
        partial=self.view();self.assertEqual(partial['known_totals']['input_tokens']['known_subtotal'],10)
        self.assertEqual(partial['family_scope_state'],'PARTIAL_OR_UNAVAILABLE')

if __name__=='__main__':unittest.main()
