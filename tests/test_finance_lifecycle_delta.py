"""Configured trials/budgets/drafts, synthetic customers only."""
import json
import sqlite3
import time
import unittest
from test_finance_spec_delta import AccountingTests as Base
from model_orchestration import ModelScheduler
from task_finance_lifecycle import trial_state,reserve_trial

class LifecycleTests(unittest.TestCase):
    tearDown=Base.tearDown
    provider=Base.provider
    model=Base.model
    role=Base.role
    qualify=Base.qualify
    assigned=Base.assigned
    parsed=Base.parsed
    execute=Base.execute
    prepare=Base.prepare
    view=Base.view
    def setUp(self):
        Base.setUp(self);self.now=time.time();self.control.clock=lambda:self.now
        project=self.authority_source.resolve_task_binding(self.control.context,'demo-b')['project_id']
        self.account={'tenant_id':'tenant-a','customer_id':'synthetic-customer','project_id':project,
          'account_ref':'synthetic-original-customer-account','task_ids':['demo-b'],
          'assistant_ids':['synthetic-assistant'],'token_quota':100,'deadline':self.now+100}
        self.authority_source.resolve_trial_account=lambda ctx,scope:dict(self.account)
        self.authority_source.authorize_finance_draft=lambda ctx,scope:self.authority_source.allow
        self.authority_source.resolve_bill_target=lambda ctx,scope,rule:{**scope,'mapping_ref':'synthetic-receiver-binding'}
    def trial(self):
        self.authority_source.rule={'rule_id':'synthetic-experience','version':'1','mode':'FREE',
          'authorization_ref':'synthetic-experience-grant','customer_lifecycle':'EXPERIENCE'}
    def queue(self,key):return self.control.queue_request('demo-b','developer',[],key)
    def adapter(self,usage):
        class Adapter:
            calls=0
            def invoke(inner,*a,**k):
                inner.calls+=1
                return {'content':'synthetic','provider_request_id':'synthetic-'+str(inner.calls),'usage':usage}
        return Adapter()
    def scheduler(self,adapter):return ModelScheduler(self.control,{'openai-compatible':adapter})

    def test_quota_first_and_equal_boundary_stop_next_not_existing_result(self):
        self.trial();self.account['token_quota']=16;self.assigned();first=self.queue('one')
        adapter=self.adapter({'input_tokens':10,'output_tokens':6,'cached_tokens':3,'reasoning_tokens':2})
        self.assertEqual(self.scheduler(adapter).run_once(now=self.now)['state'],'SUCCEEDED')
        state=trial_state(self.control,'demo-b',self.now)
        self.assertEqual(state['known_tokens'],16);self.assertEqual(state['state'],'TRIAL_ENDED_QUOTA')
        second=self.queue('two');blocked=self.scheduler(adapter).run_once(now=self.now+1)
        self.assertEqual(blocked['reason'],'TRIAL_ENDED_QUOTA');self.assertEqual(adapter.calls,1)
        row=self.control.db.execute('SELECT state FROM model_requests WHERE request_id=?',(first['request_id'],)).fetchone()
        self.assertEqual(row['state'],'SUCCEEDED')
        self.assertEqual(self.control.db.execute('SELECT attempts FROM model_requests WHERE request_id=?',(second['request_id'],)).fetchone()[0],0)
        self.assertEqual(self.control.db.execute("SELECT COUNT(*) FROM model_audit WHERE action='FINANCE_TRIAL_NOTICE'").fetchone()[0],1)
        self.queue('three');self.scheduler(adapter).run_once(now=self.now+2)
        self.assertEqual(self.control.db.execute("SELECT COUNT(*) FROM model_audit WHERE action='FINANCE_TRIAL_NOTICE'").fetchone()[0],1)

    def test_time_first_slow_use_and_equal_deadline(self):
        self.trial();self.assigned();self.account['deadline']=self.now+10
        self.assertEqual(trial_state(self.control,'demo-b',self.now+9)['state'],'AVAILABLE')
        self.assertEqual(trial_state(self.control,'demo-b',self.now+10)['state'],'TRIAL_ENDED_TIME')
        self.queue('slow');adapter=self.adapter({'input_tokens':1,'output_tokens':1})
        self.assertEqual(self.scheduler(adapter).run_once(now=self.now+10)['reason'],'TRIAL_ENDED_TIME')
        self.assertEqual(adapter.calls,0)

    def test_missing_config_and_unknown_usage_do_not_invent_remaining(self):
        self.trial();self.assigned();self.account['token_quota']=None
        self.assertEqual(trial_state(self.control,'demo-b',self.now)['state'],'TRIAL_CONFIG_PENDING')
        self.account['token_quota']=100;self.queue('unknown')
        adapter=self.adapter({});self.assertEqual(self.scheduler(adapter).run_once(now=self.now)['state'],'SUCCEEDED')
        state=trial_state(self.control,'demo-b',self.now)
        self.assertEqual(state['state'],'TRIAL_USAGE_UNKNOWN');self.assertIsNone(state['remaining_tokens'])
        self.queue('no-fake-free');self.assertEqual(self.scheduler(adapter).run_once(now=self.now+1)['reason'],'TRIAL_USAGE_UNKNOWN')
        self.assertEqual(adapter.calls,1)

    def test_two_db_transactions_serialize_account_and_replay(self):
        self.trial();self.assigned();req=self.queue('reserve')
        row=self.control.db.execute('SELECT * FROM model_requests WHERE request_id=?',(req['request_id'],)).fetchone()
        other=sqlite3.connect(self.db,timeout=0)
        try:
            self.control.db.execute('BEGIN IMMEDIATE')
            first=reserve_trial(self.control,row,1,self.now);self.assertEqual(first['state'],'RESERVED')
            with self.assertRaises(sqlite3.OperationalError):other.execute('BEGIN IMMEDIATE')
            self.control.db.commit()
            self.control.db.execute('BEGIN IMMEDIATE')
            self.assertEqual(reserve_trial(self.control,row,1,self.now)['state'],'TRIAL_IN_FLIGHT')
            self.control.db.rollback()
            self.assertEqual(self.control.db.execute("SELECT COUNT(*) FROM model_audit WHERE action='FINANCE_TRIAL_RESERVE'").fetchone()[0],1)
        finally:other.close()

    def test_native_preconsumption_gate_and_accepted_no_parallel_calls(self):
        from test_model_fallback_delta import RuntimeFixture
        self.trial();self.assigned();runtime=RuntimeFixture();runtime.response='ACCEPTED'
        self.control.gateway_runtime=runtime
        for key in ('native-one','native-two'):
            self.control.queue_request('demo-b','developer',[],key,dispatch_mode='gateway-native')
        self.assertEqual(ModelScheduler(self.control).run_once(now=self.now)['state'],'RUNNING')
        second=ModelScheduler(self.control).run_once(now=self.now+1)
        self.assertEqual(second['reason'],'TRIAL_IN_FLIGHT')
        self.assertEqual(len(runtime.calls),1)

    def test_cross_terminal_does_not_reset_original_trial(self):
        self.prepare();self.trial();self.account['token_quota']=16
        for terminal in ('desktop','future-app','private-secretary'):
            self.account['terminal']=terminal
            state=trial_state(self.control,'demo-b',self.now)
            self.assertEqual(state['known_tokens'],16);self.assertEqual(state['state'],'TRIAL_ENDED_QUOTA')
        self.account['customer_id']='other-customer'
        self.assertEqual(trial_state(self.control,'demo-b',self.now)['state'],'TRIAL_BINDING_UNKNOWN')

    def test_proposed_annual_is_not_trial_or_signed_bill(self):
        self.authority_source.rule={'rule_id':'synthetic-proposal','version':'1','mode':'PAID',
          'authorization_ref':'synthetic-proposal-source','customer_lifecycle':'PROSPECT',
          'settlement_mode':'ANNUAL','contract_state':'PROPOSED'}
        self.control.consume_finance_rule('demo-b')
        self.assertEqual(trial_state(self.control,'demo-b',self.now)['state'],'NOT_APPLICABLE')
        draft=self.control.finance_bill_draft('demo-b')['draft']
        self.assertIsNone(draft['amount']);self.assertEqual(draft['send_state'],'NOT_SENT')
        self.assertEqual(draft['configuration_state'],'PENDING_CONFIGURATION');self.assertIsNone(draft['collected'])

    def test_annual_package_bill_is_period_once_not_per_article(self):
        self.authority_source.rule={'rule_id':'synthetic-annual','version':'1','mode':'PAID',
          'authorization_ref':'synthetic-signed-authorization','contract_ref':'synthetic-contract',
          'customer_lifecycle':'ACTIVE','settlement_mode':'ANNUAL','contract_state':'SIGNED',
          'period_ref':'synthetic-period','period_from':'0','period_until':'9999999999',
          'included_scope_ref':'synthetic-included-scope','currency':'CNY','period_amount':'1200',
          'source_ref':'synthetic-contract-price'}
        self.control.consume_finance_rule('demo-b');self.control.consume_finance_rule('demo-a')
        first=self.control.finance_bill_draft('demo-b');second=self.control.finance_bill_draft('demo-a')
        self.assertEqual(first['bill_id'],second['bill_id']);self.assertEqual(second['state'],'DUPLICATE')
        self.assertEqual(first['draft']['amount'],'1200.00')
        self.assertEqual(self.view()['customer_receivable'],'0')
        self.assertEqual(self.control.db.execute("SELECT COUNT(*) FROM model_audit WHERE action='FINANCE_BILL_DRAFT'").fetchone()[0],1)

    def test_budget_is_forecast_not_task_gate_and_draft_not_send(self):
        self.authority_source.resolve_task_budget=lambda ctx,scope:{'budget_id':'synthetic-budget','version':'1',
          'amount':'0.01','currency':'CNY','source_ref':'synthetic-budget-source'}
        self.assertEqual(self.control.finance_budget_snapshot('demo-b')['state'],'RECORDED')
        self.prepare()
        view=self.view();self.assertEqual(view['budget_enforcement'],'FACT_ONLY_NO_TASK_GATE')
        self.assertEqual(view['budgets'][0]['kind'],'FORECAST_NOT_ACTUAL')
        first=self.control.finance_bill_draft('demo-b');second=self.control.finance_bill_draft('demo-b')
        self.assertEqual(first['bill_id'],second['bill_id']);self.assertEqual(second['state'],'DUPLICATE')
        self.assertEqual(first['draft']['send_state'],'NOT_SENT');self.assertIsNone(first['draft']['collected'])

    def test_conflicting_usage_has_no_fake_remaining_until_referenced_correction(self):
        import copy
        req=self.prepare();self.trial()
        initial=self.view()['usage_history'][0]
        source={k:v for k,v in initial.items() if k!='event_id'}
        changed=copy.deepcopy(source);changed['usage']['input_tokens']=999
        self.assertEqual(self.control.observe_finance_usage(req['request_id'],1,changed)[1],'CONFLICT')
        pending=trial_state(self.control,'demo-b',self.now)
        self.assertEqual(pending['state'],'TRIAL_USAGE_UNKNOWN');self.assertIsNone(pending['remaining_tokens'])
        revised=copy.deepcopy(source);revised.update(source_version='v2',supersedes=initial['event_id'])
        self.control.observe_finance_usage(req['request_id'],1,revised)
        restored=trial_state(self.control,'demo-b',self.now)
        self.assertEqual(restored['state'],'AVAILABLE');self.assertEqual(restored['remaining_tokens'],84)

if __name__=='__main__':unittest.main()
