"""Configured lifecycle/period drafts/trial admission on the existing audit DB.
No account registry, mapping writer, delivery, payment, or automatic cancellation.
"""
import json
from decimal import Decimal, ROUND_HALF_UP, InvalidOperation
from task_finance_metering import event, history, binding, billing, decimal, digest


def current_rule(control,task_id,authority,scope):
    selected=authority.resolve_billing_rule(control.context,scope)
    if not isinstance(selected,dict):return None
    picked=next(((i,b) for i,b in history(control,task_id,'BILLING_RULE') if
      (b['rule_id'],b['version'],b['mapping_ref'])==(selected.get('rule_id'),selected.get('version'),scope['mapping_ref'])),None)
    if picked is None:return None
    if any(c.get('original_event_id')==picked[0] for _,c in history(control,task_id,'CONFLICT')):return None
    return picked[1]


def capture_budget(control,task_id):
    try:authority,scope=binding(control,task_id)
    except ValueError:return {'state':'UNKNOWN','reason':'BINDING_NOT_CONNECTED'}
    reader=getattr(authority,'resolve_task_budget',None)
    source=reader(control.context,scope) if reader else None
    if not isinstance(source,dict):return {'state':'UNKNOWN','reason':'BUDGET_NOT_CONFIGURED'}
    keys=('budget_id','version','amount','currency','source_ref')
    body={k:(source.get(k) if isinstance(source.get(k),str) and len(source[k])<=256 else None) for k in keys}
    body.update(task_id=task_id,kind='FORECAST_NOT_ACTUAL',enforcement='FACT_ONLY_NO_TASK_GATE')
    if any(body[k] is None for k in keys):return {'state':'UNKNOWN','reason':'BUDGET_INCOMPLETE'}
    try:decimal(body['amount'])
    except ValueError:return {'state':'UNKNOWN','reason':'BUDGET_AMOUNT_UNKNOWN'}
    i,state=event(control,'BUDGET',[task_id,body['budget_id'],body['version']],body,control.clock())
    return {'state':state,'event_id':i}


def draft_bill(control,task_id):
    authority,scope=binding(control,task_id,read=True)
    authorize=getattr(authority,'authorize_finance_draft',None)
    if authorize is None or authorize(control.context,scope) is not True:
        raise ValueError('FINANCE_DRAFT_DENIED')
    rule=current_rule(control,task_id,authority,scope)
    calculated=billing(rule,control.clock())
    package=bool(rule and rule.get('settlement_mode') in ('MONTHLY','ANNUAL'))
    amount=calculated['receivable'];currency=calculated['currency']
    if package:
        amount=None
        if calculated['state']=='PACKAGE_INCLUDED_NO_PER_TASK_CHARGE' and all(rule.get(k) for k in ('period_amount','currency','source_ref')):
            try:amount=str(decimal(rule['period_amount']).quantize(Decimal('0.01'),rounding=ROUND_HALF_UP))
            except (ValueError,InvalidOperation):pass
    target_reader=getattr(authority,'resolve_bill_target',None)
    target=target_reader(control.context,scope,rule) if target_reader else None
    target_ref=None
    if isinstance(target,dict) and all(target.get(k)==scope[k] for k in ('tenant_id','customer_id','project_id')):
        value=target.get('mapping_ref')
        target_ref=value if isinstance(value,str) and len(value)<=256 else None
    identity=[scope['customer_id'],scope['project_id'],
      rule.get('contract_ref') if rule else None,rule.get('period_ref') if rule else None,
      'PACKAGE' if package and rule.get('contract_ref') and rule.get('period_ref') else task_id]
    body={'task_id':task_id,'customer_id':scope['customer_id'],'project_id':scope['project_id'],
      'rule_id':rule.get('rule_id') if rule else None,'rule_version':rule.get('version') if rule else None,
      'period_ref':rule.get('period_ref') if rule else None,'amount':amount,'currency':currency,
      'generation_state':'DRAFT','send_state':'NOT_SENT','receivable_state':calculated['state'],
      'collected':None,'refund':None,'recipient_mapping_ref':target_ref,
      'configuration_state':'READY_DRAFT_ONLY' if amount is not None and target_ref else 'PENDING_CONFIGURATION'}
    i=digest(['FINANCE_',control.tenant_id,'BILL_DRAFT',identity])
    old=control.db.execute('SELECT detail_json FROM model_audit WHERE tenant_id=? AND audit_id=?',(control.tenant_id,i)).fetchone()
    if package and old:body['task_id']=json.loads(old['detail_json'])['task_id']
    i,state=event(control,'BILL_DRAFT',identity,body,control.clock())
    if state!='CONFLICT':event(control,'BILL_TASK_LINK',[i,task_id],{'task_id':task_id,'bill_id':i},control.clock())
    return {'bill_id':i,'state':state,'draft':body}


def trial_state(control,task_id,now):
    authority=getattr(control.gateway,'finance_metadata_authority',None)
    if authority is None:return {'state':'NOT_CONNECTED'}
    # Classification comes from the original authority, never from a user label.
    try:authority,scope=binding(control,task_id)
    except ValueError:
        classifier=getattr(authority,'task_entitlement_kind',None)
        return {'state':'TRIAL_BINDING_UNKNOWN' if classifier and classifier(control.context,task_id)=='EXPERIENCE' else 'NOT_APPLICABLE'}
    rule=authority.resolve_billing_rule(control.context,scope)
    classifier=getattr(authority,'task_entitlement_kind',None)
    if (not isinstance(rule,dict) or rule.get('customer_lifecycle')!='EXPERIENCE') and not (classifier and classifier(control.context,task_id)=='EXPERIENCE'):
        return {'state':'NOT_APPLICABLE'}
    reader=getattr(authority,'resolve_trial_account',None)
    account=reader(control.context,scope) if reader else None
    if not isinstance(account,dict):return {'state':'TRIAL_CONFIG_PENDING'}
    if any(account.get(k)!=scope[k] for k in ('tenant_id','customer_id','project_id')):
        return {'state':'TRIAL_BINDING_UNKNOWN'}
    tasks=account.get('task_ids');assistants=account.get('assistant_ids')
    quota=account.get('token_quota');until=account.get('deadline')
    if (not isinstance(account.get('account_ref'),str) or not account['account_ref'] or
        not isinstance(tasks,list) or task_id not in tasks or
        not isinstance(assistants,list) or scope['assistant_id'] not in assistants or
        type(quota) is not int or quota<0 or type(until) not in (int,float) or
        not Decimal(str(until)).is_finite() or until<0):
        return {'state':'TRIAL_CONFIG_PENDING'}
    if now>=until:return {'state':'TRIAL_ENDED_TIME','account_ref':account['account_ref'],'deadline':until,'token_quota':quota}
    # Each confirmed attempt appears once; revisions replace only the projection.
    total=0;unknown=0
    for tid in set(tasks):
        try:_,member=binding(control,tid)
        except (ValueError,KeyError):return {'state':'TRIAL_BINDING_UNKNOWN'}
        if any(member[k]!=scope[k] for k in ('tenant_id','customer_id','project_id')) or member['assistant_id'] not in assistants:
            return {'state':'TRIAL_BINDING_UNKNOWN'}
        events=history(control,tid,'USAGE');finals=[(i,b) for i,b in events if b['final']]
        replaced={b['supersedes'] for _,b in finals}
        final_heads=[(i,b) for i,b in finals if i not in replaced]
        conflicts=history(control,tid,'CONFLICT')
        for event_id,b in final_heads:
            values=b['usage']
            disputed=any(c.get('original_event_id')==event_id for _,c in conflicts)
            if all(b['usage_states'][k]=='NOT_APPLICABLE' for k in ('input_tokens','output_tokens')) and not disputed:continue
            missing=(b.get('contract_version') not in ('OPENAI_CHAT_USAGE_V1','INPUT_OUTPUT_INCLUSIVE_V1') or
                values['input_tokens'] is None or values['output_tokens'] is None)
            if missing or disputed:unknown+=1
            if not missing:total+=values['input_tokens']+values['output_tokens']
        # Running/legacy attempts without confirmed usage are not free zeroes.
        registered={(b['request_id'],b['attempt_number']) for _,b in final_heads}
        attempts=control.db.execute('''SELECT a.request_id,a.attempt_number FROM model_usage_attempts a
          JOIN model_requests r ON r.tenant_id=a.tenant_id AND r.request_id=a.request_id
          WHERE a.tenant_id=? AND r.task_id=?''',(control.tenant_id,tid))
        unknown+=sum((r['request_id'],r['attempt_number']) not in registered for r in attempts)
    state='TRIAL_ENDED_QUOTA' if total>=quota else 'TRIAL_USAGE_UNKNOWN' if unknown else 'AVAILABLE'
    return {'state':state,'account_ref':account['account_ref'],'known_tokens':total,
      'unknown_count':unknown,'remaining_tokens':quota-total if not unknown and state=='AVAILABLE' else None,
      'deadline':until,'token_quota':quota}


def reserve_trial(control,row,attempt_number,now):
    """Must run inside the original BEGIN IMMEDIATE pre-consumption transaction.

    Serialize new calls for an account until original receipt settlement. No
    cancellation of an already running task; unknown effects require its query.
    """
    if not control.db.in_transaction:raise ValueError('TRIAL_CANONICAL_TRANSACTION_REQUIRED')
    now=max(now,control.clock())
    status=trial_state(control,row['task_id'],now)
    if status['state'] in ('NOT_CONNECTED','NOT_APPLICABLE'):return status
    if status['state']!='AVAILABLE':return status
    account=status['account_ref']
    rows=control.db.execute("SELECT audit_id,action,detail_json FROM model_audit WHERE tenant_id=? AND action IN ('FINANCE_TRIAL_RESERVE','FINANCE_TRIAL_RELEASE')",(control.tenant_id,))
    entries=[(r['audit_id'],r['action'],json.loads(r['detail_json'])) for r in rows]
    released={b['reservation_id'] for _,action,b in entries if action=='FINANCE_TRIAL_RELEASE'}
    if any(b['account_ref']==account and i not in released for i,action,b in entries if action=='FINANCE_TRIAL_RESERVE'):
        return dict(status,state='TRIAL_IN_FLIGHT')
    body={'task_id':row['task_id'],'request_id':row['request_id'],
      'attempt_number':attempt_number,'account_ref':account}
    i,state=event(control,'TRIAL_RESERVE',[row['request_id'],attempt_number],body,now)
    return dict(status,state='RESERVED',reservation_id=i)


def trial_notice(control,row,status):
    if status.get('state') not in ('TRIAL_ENDED_TIME','TRIAL_ENDED_QUOTA'):return None
    try:_,scope=binding(control,row['task_id'])
    except ValueError:return None
    identity=[status.get('account_ref'),status['state'],status.get('token_quota'),status.get('deadline')]
    i=digest(['FINANCE_',control.tenant_id,'TRIAL_NOTICE',identity])
    old=control.db.execute('SELECT audit_id FROM model_audit WHERE tenant_id=? AND audit_id=?',(control.tenant_id,i)).fetchone()
    if old:return {'event_id':i,'state':'DUPLICATE'}
    body={'task_id':row['task_id'],'request_id':row['request_id'],**scope,
      'reason':status['state'],'account_ref':status.get('account_ref'),
      'delivery_state':'PENDING_ORIGINAL_BRIDGE','mapping_ref':scope['mapping_ref']}
    i,state=event(control,'TRIAL_NOTICE',identity,body,control.clock())
    return {'event_id':i,'state':state}


def release_trial(control,row,attempt_number,state):
    if state in ('UNKNOWN','RUNNING'):return
    reservations=history(control,row['task_id'],'TRIAL_RESERVE')
    for i,b in reservations:
        if b['request_id']==row['request_id'] and b['attempt_number']==attempt_number:
            event(control,'TRIAL_RELEASE',[i],{'task_id':row['task_id'],
              'reservation_id':i,'account_ref':b['account_ref']},control.clock())
