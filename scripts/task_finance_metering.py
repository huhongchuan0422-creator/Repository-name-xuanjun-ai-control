"""Accounting metadata on existing ModelControl/model_audit, not a task ledger.

Only a host-injected authority may resolve bridge bindings, authorize reads,
or supply approved billing/price rules. No JSON grants, routing, or payments.
"""
import hashlib
import json
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP, localcontext

FIELDS=('input_tokens','output_tokens','cached_tokens','cache_write_tokens','reasoning_tokens')
STATES=('KNOWN','UNKNOWN','NOT_SUPPORTED','NOT_APPLICABLE')
PREFIX='FINANCE_'


def canonical(value):
    return json.dumps(value,sort_keys=True,separators=(',',':'),ensure_ascii=False)


def digest(value):
    return hashlib.sha256(canonical(value).encode()).hexdigest()


def decimal(value):
    # Never import binary floating point as an exact monetary amount.
    if not isinstance(value,str):raise ValueError('DECIMAL_STRING_REQUIRED')
    try:out=Decimal(value)
    except InvalidOperation:raise ValueError('DECIMAL_REQUIRED')
    if not out.is_finite() or out<0:raise ValueError('NONNEGATIVE_DECIMAL_REQUIRED')
    return out


def resource_values(value):
    value=value if isinstance(value,dict) else {}
    out={}
    for name in ('credits','subscription_tokens','official_reported_cost','invoice_confirmed_cost'):
        source=value.get(name)
        out[name]=None
        if not isinstance(source,dict):continue
        if any(not isinstance(source.get(k),str) or not source[k] or len(source[k])>256 for k in ('value','unit','source_ref')):continue
        if name.endswith('_cost') and (not isinstance(source.get('currency'),str) or not source['currency']):continue
        try:amount=decimal(source['value'])
        except ValueError:continue
        out[name]={'value':str(amount),'unit':source['unit'],'source_ref':source['source_ref'],
          'currency':source.get('currency') if isinstance(source.get('currency'),str) else None}
    return out


def event(control,action,identity,body,at):
    event_id=digest([PREFIX,control.tenant_id,action,identity])
    encoded=canonical(body)
    old=control.db.execute('SELECT detail_json FROM model_audit WHERE audit_id=? AND tenant_id=?',
      (event_id,control.tenant_id)).fetchone()
    if old is not None:
        if old['detail_json']==encoded:return event_id,'DUPLICATE'
        conflict_id=digest([event_id,encoded])
        conflict={'original_event_id':event_id,'candidate':body}
        control.db.execute('INSERT OR IGNORE INTO model_audit VALUES (?,?,?,?,?,?,?)',
          (conflict_id,control.tenant_id,control.context['principal_id'],
           PREFIX+'CONFLICT',body['task_id'],canonical(conflict),at))
        return event_id,'CONFLICT'
    control.db.execute('INSERT INTO model_audit VALUES (?,?,?,?,?,?,?)',
      (event_id,control.tenant_id,control.context['principal_id'],PREFIX+action,
       body['task_id'],encoded,at))
    return event_id,'RECORDED'


def history(control,task_id,action):
    return [(x['audit_id'],dict(json.loads(x['detail_json']),recorded_at=x['observed_at'])) for x in control.db.execute(
      'SELECT audit_id,detail_json,observed_at FROM model_audit WHERE tenant_id=? AND target_id=? AND action=? ORDER BY observed_at,audit_id',
      (control.tenant_id,task_id,PREFIX+action))]


def observe(control,request_id,attempt_number,source):
    """Caller owns transaction; immutable observations, conflicts never overwrite.

    Each version is a cumulative snapshot, only final confirmations enter totals.
    Revisions after a final must explicitly supersede the same attempt's event.
    """
    row=control.db.execute('SELECT * FROM model_requests WHERE tenant_id=? AND request_id=?',
      (control.tenant_id,request_id)).fetchone()
    if row is None:raise ValueError('FINANCE_REQUEST_UNKNOWN')
    if type(attempt_number) is not int or not 1<=attempt_number<=row['attempts']:
        raise ValueError('FINANCE_ATTEMPT_UNKNOWN')
    values={};states={}
    incoming=source.get('usage') if isinstance(source.get('usage'),dict) else {}
    incoming_states=source.get('usage_states') if isinstance(source.get('usage_states'),dict) else {}
    for name in FIELDS:
        value=incoming.get(name)
        values[name]=value if type(value) is int and value>=0 else None
        states[name]='KNOWN' if values[name] is not None else incoming_states.get(name,'UNKNOWN')
        if states[name] not in STATES or states[name]=='KNOWN' and values[name] is None:
            states[name]='UNKNOWN'
    inclusive=source.get('contract_version') in ('OPENAI_CHAT_USAGE_V1','INPUT_OUTPUT_INCLUSIVE_V1')
    for detail,base in (('cached_tokens','input_tokens'),('reasoning_tokens','output_tokens')):
        if inclusive and values[detail] is not None and values[base] is not None and values[detail]>values[base]:
            values[detail]=None;states[detail]='UNKNOWN'
    # All persisted strings here are narrow metadata, never provider content.
    def text(key):
        value=source.get(key)
        return value if isinstance(value,str) and len(value)<=256 else None
    body={'task_id':row['task_id'],'request_id':request_id,'attempt_number':attempt_number,
      'usage':values,'usage_states':states,'resources':resource_values(source.get('resources')),'final':source.get('final') is True,
      'source_event_id':text('source_event_id'),'source_version':text('source_version'),
      'source_ref':text('source_ref'),'provider_request_id':None if text('provider_request_id') in ('UNKNOWN','unknown') else text('provider_request_id'),
      'run_id':text('run_id'),'phase':text('phase'),'provider_id':text('provider_id'),
      'model_id':text('model_id'),'billing_route':text('billing_route'),
      'contract_version':text('contract_version'),'supersedes':text('supersedes'),
      'relations':{'cached_tokens':'INCLUDED_IN_INPUT' if inclusive else 'UNKNOWN','reasoning_tokens':'INCLUDED_IN_OUTPUT' if inclusive else 'UNKNOWN','cache_write_tokens':'UNKNOWN'},
      'outcome':text('outcome'),'source_type':'PROVIDER_RESPONSE' if text('contract_version')=='OPENAI_CHAT_USAGE_V1' else 'TRUSTED_METADATA',
      'unit':'TOKEN','field_names':({'input_tokens':'usage.prompt_tokens','output_tokens':'usage.completion_tokens','cached_tokens':'usage.prompt_tokens_details.cached_tokens','reasoning_tokens':'usage.completion_tokens_details.reasoning_tokens'} if text('contract_version')=='OPENAI_CHAT_USAGE_V1' else None)}
    if not body['source_event_id'] or not body['source_version']:
        raise ValueError('FINANCE_STABLE_SOURCE_ID_REQUIRED')
    identity=[request_id,attempt_number,body['source_event_id'],body['source_version']]
    own_id=digest([PREFIX,control.tenant_id,'USAGE',identity])
    prior=[(i,b) for i,b in history(control,row['task_id'],'USAGE')
      if b['request_id']==request_id and b['attempt_number']==attempt_number]
    if body['supersedes']:
        original=next((b for i,b in prior if i==body['supersedes']),None)
        if original:
            body['correction_delta']={k:values[k]-original['usage'][k] if values[k] is not None and original['usage'][k] is not None else None for k in FIELDS}
    # A shared provider call cannot be fully booked into another task/request.
    if body['provider_request_id'] and body['provider_id']:
        candidates=control.db.execute("SELECT audit_id,detail_json FROM model_audit WHERE tenant_id=? AND action='FINANCE_USAGE'",(control.tenant_id,))
        shared=None
        for candidate in candidates:
            existing=json.loads(candidate['detail_json'])
            if (existing['provider_request_id']==body['provider_request_id'] and existing['provider_id']==body['provider_id'] and
                (existing['request_id'],existing['attempt_number'])!=(request_id,attempt_number)):
                shared=candidate;break
        if shared:
            event(control,'CONFLICT',[own_id,'SHARED_PROVIDER_CALL'],
              {'task_id':row['task_id'],'original_event_id':shared['audit_id'],'candidate':body},control.clock())
            control.db.execute('''INSERT OR IGNORE INTO model_usage_attempts(tenant_id,request_id,attempt_number,provider_id,model_id,input_tokens,output_tokens,cost_state,cost_value,outcome,observed_at) VALUES (?,?,?,?,?,?,?,?,?,?,?)''',(control.tenant_id,request_id,attempt_number,body['provider_id'] or 'UNKNOWN',body['model_id'] or 'UNKNOWN',None,None,'UNKNOWN',None,'UNALLOCATED',control.clock()))
            return own_id,'UNALLOCATED'
    # Same identity must be compared before checking its revision chain.
    if any(i==own_id for i,_ in prior):
        return event(control,'USAGE',identity,body,control.clock())
    finals=[(i,b) for i,b in prior if b['final']]
    replaced={b['supersedes'] for _,b in finals}
    heads=[(i,b) for i,b in finals if i not in replaced]
    if body['supersedes'] and (len(heads)!=1 or heads[0][0]!=body['supersedes']):
        _,status=event(control,'CONFLICT',[own_id,'BAD_CORRECTION'],
          {'task_id':row['task_id'],'original_event_id':body['supersedes'],'candidate':body},control.clock())
        return own_id,'CONFLICT'
    if body['final'] and heads and not body['supersedes']:
        event(control,'CONFLICT',[own_id,'UNREFERENCED_REVISION'],
          {'task_id':row['task_id'],'original_event_id':heads[0][0],'candidate':body},control.clock())
        return own_id,'CONFLICT'
    # Decimal/integer differences are explicit; unknown->known is not a fake 0 delta.
    if body['supersedes']:
        old=heads[0][1]['usage']
        body['correction_delta']={k:values[k]-old[k] if values[k] is not None and old[k] is not None else None for k in FIELDS}
    result=event(control,'USAGE',identity,body,control.clock())
    control.db.execute('''INSERT OR IGNORE INTO model_usage_attempts(
      tenant_id,request_id,attempt_number,provider_id,model_id,input_tokens,
      output_tokens,cost_state,cost_value,outcome,observed_at,task_id,attempt_id)
      VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)''',(control.tenant_id,request_id,
      attempt_number,body['provider_id'] or 'UNKNOWN',body['model_id'] or 'UNKNOWN',
      values['input_tokens'] if body['final'] else None,
      values['output_tokens'] if body['final'] else None,'UNKNOWN',None,
      body['outcome'] or 'UNKNOWN',control.clock(),row['task_id'],row['attempt_id']))
    return result


def binding(control,task_id,read=False):
    control.gateway.assert_task_context(control.context,task_id)
    authority=getattr(control.gateway,'finance_metadata_authority',None)
    if authority is None:raise ValueError('FINANCE_AUTHORITY_NOT_CONNECTED')
    meta=control.db.execute('SELECT project_id FROM gateway_task_metadata WHERE tenant_id=? AND task_id=?',
      (control.tenant_id,task_id)).fetchone()
    resolved=authority.resolve_task_binding(control.context,task_id)
    required=('tenant_id','task_id','project_id','customer_id','assistant_id','mapping_ref')
    if not isinstance(resolved,dict) or any(not isinstance(resolved.get(k),str) or not resolved[k] for k in required):
        raise ValueError('FINANCE_BINDING_UNKNOWN')
    if (resolved['tenant_id']!=control.tenant_id or resolved['task_id']!=task_id or
            meta is None or resolved['project_id']!=meta['project_id']):
        raise ValueError('FINANCE_BINDING_MISMATCH')
    scope={k:resolved[k] for k in required}
    if read and authority.authorize_finance_read(control.context,scope) is not True:
        raise ValueError('FINANCE_READ_DENIED')
    return authority,scope


def capture_rule(control,task_id):
    # The authority is injected by existing service/bridge custodian, not request JSON.
    try:authority,scope=binding(control,task_id)
    except ValueError:return {'state':'UNKNOWN','reason':'BINDING_NOT_CONNECTED'}
    source=authority.resolve_billing_rule(control.context,scope)
    if source is None:return {'state':'UNKNOWN','reason':'RULE_NOT_CONNECTED'}
    keys=('rule_id','version','mode','authorization_ref','contract_ref','currency',
      'unit','unit_price','quantity','valid_from','valid_until','source_ref',
      'customer_lifecycle','settlement_mode','contract_state','period_ref',
      'period_from','period_until','period_amount','included_scope_ref',
      'overage_rule_ref','entitlement_ref','trial_until','trial_quota','expiry_policy')
    body={k:(source.get(k) if isinstance(source.get(k),str) and len(source[k])<=256 else None) for k in keys}
    body.update(task_id=task_id,mapping_ref=scope['mapping_ref'])
    if (body['mode'] not in ('PAID','FREE','INTERNAL') or
            not body['rule_id'] or not body['version'] or not body['authorization_ref']):
        return {'state':'UNKNOWN','reason':'AUTHORIZED_RULE_INCOMPLETE'}
    event_id,status=event(control,'BILLING_RULE',[task_id,body['rule_id'],body['version']],body,control.clock())
    return {'state':status,'event_id':event_id}


def billing(rule,now):
    out={'mode':rule.get('mode') if rule else None,'receivable':None,'currency':None,
      'rule_ref':rule.get('authorization_ref') if rule else None,'price_version':rule.get('version') if rule else None,
      'state':'UNKNOWN','approval_state':'UNKNOWN','collected':None,'refund':None}
    if not rule:return out
    if rule.get('valid_from') is not None or rule.get('valid_until') is not None:
        try:
            if not decimal(rule['valid_from'])<=Decimal(str(now))<decimal(rule['valid_until']):return out
        except (ValueError,KeyError):return out
    out.update(customer_lifecycle=rule.get('customer_lifecycle'),
      settlement_mode=rule.get('settlement_mode'),contract_state=rule.get('contract_state'))
    if rule.get('customer_lifecycle')=='EXPERIENCE':
        if not all(rule.get(k) for k in ('entitlement_ref','trial_until','trial_quota')):
            out['state']='PENDING_ENTITLEMENT';return out
        try:
            if Decimal(str(now))>=decimal(rule['trial_until']):
                out['state']='EXPERIENCE_EXPIRED_NO_AUTO_CHARGE';return out
        except ValueError:return out
    if rule['mode'] in ('FREE','INTERNAL'):
        out.update(receivable='0',currency=rule.get('currency'),state='KNOWN_AUTHORIZED_ZERO')
        return out
    if rule.get('contract_state')!='SIGNED':return out
    if rule.get('settlement_mode') in ('MONTHLY','ANNUAL'):
        if all(rule.get(k) for k in ('contract_ref','period_ref','period_from','period_until','included_scope_ref')):
            out.update(receivable='0',currency=rule.get('currency'),state='PACKAGE_INCLUDED_NO_PER_TASK_CHARGE')
        return out
    if rule.get('settlement_mode')!='PER_USE':return out
    required=('contract_ref','currency','unit','unit_price','quantity','valid_from','valid_until','source_ref')
    if any(rule.get(k) in (None,'') for k in required):return out
    try:
        if not decimal(rule['valid_from'])<=Decimal(str(now))<decimal(rule['valid_until']):return out
        with localcontext() as ctx:
            ctx.prec=40
            amount=(decimal(rule['unit_price'])*decimal(rule['quantity'])).quantize(Decimal('0.01'),rounding=ROUND_HALF_UP)
        out.update(receivable=str(amount),currency=rule['currency'],state='KNOWN_CONTRACT',
          contract_ref=rule['contract_ref'],unit=rule['unit'],rounding='ROUND_HALF_UP_0.01')
    except (ValueError,InvalidOperation):pass
    return out


def runtime_observe(control,row,attempt_number,metadata,state,kind):
    route=metadata.get('actualRoute');route=route if isinstance(route,dict) else {}
    usage=metadata.get('usage') or {}
    final=metadata.get('usageFinal',state not in ('UNKNOWN','RUNNING','RETRY_WAIT')) is True
    def identity(key,fallback):
        value=metadata.get(key)
        return value if isinstance(value,str) and 0<len(value)<=256 else fallback
    source={'source_event_id':identity('usageEventId',kind+':'+row['request_id']),
      'source_version':identity('usageVersion','final' if final else 'pending'),
      'final':final,'usage':usage,'usage_states':metadata.get('usageStates'),'resources':metadata.get('usageResources'),'supersedes':metadata.get('usageSupersedes'),
      'provider_request_id':metadata.get('providerRequestId') or metadata.get('provider_request_id'),
      'run_id':metadata.get('runId'),'source_ref':metadata.get('usageSourceRef'),
      'phase':metadata.get('usagePhase') if metadata.get('usagePhase') in ('RECEPTION_AI','CENTER_AI','PROFESSIONAL_AI') else 'PROFESSIONAL_AI','outcome':state,
      'provider_id':route.get('provider') if kind=='NATIVE' else row['provider_id'],
      'model_id':route.get('model') if kind=='NATIVE' else row['model_id'],
      'billing_route':route.get('billingRoute') if kind=='NATIVE' else 'DIRECT_ADAPTER',
      'contract_version':metadata.get('usageContractVersion') or ('OPENAI_CHAT_USAGE_V1' if kind=='DIRECT' else None)}
    result=observe(control,row['request_id'],attempt_number,source)
    from task_finance_lifecycle import release_trial
    release_trial(control,row,attempt_number,state)
    return result


def estimate(row,price,now):
    if not isinstance(price,dict):return None
    required=('version','currency','unit','valid_from','valid_until','source_ref',
      'provider_id','model_id','billing_route','input_unit_price','output_unit_price')
    if any(price.get(k) in (None,'') for k in required):return None
    if any(price[k]!=row.get(k) for k in ('provider_id','model_id','billing_route')):return None
    if price['unit']!='TOKEN_INPUT_OUTPUT_INCLUSIVE':return None
    if row.get('input_tokens') is None or row.get('output_tokens') is None:return None
    try:
        if not decimal(price['valid_from'])<=Decimal(str(now))<decimal(price['valid_until']):return None
        with localcontext() as ctx:
            ctx.prec=40
            amount=(Decimal(row['input_tokens'])*decimal(price['input_unit_price'])+
              Decimal(row['output_tokens'])*decimal(price['output_unit_price'])).quantize(
                Decimal('0.00000001'),rounding=ROUND_HALF_UP)
        return {'amount':str(amount),'currency':price['currency'],'price_version':price['version'],
          'source_ref':price['source_ref'],'kind':'ESTIMATE','rounding':'ROUND_HALF_UP_0.00000001'}
    except (ValueError,InvalidOperation):return None


def project(control,task_id,legacy_rows):
    authority,scope=binding(control,task_id,read=True)
    included={task_id}|{r['task_id'] for r in legacy_rows}
    events=[entry for tid in sorted(included) for entry in history(control,tid,'USAGE')]
    finals=[(i,b) for i,b in events if b['final']]
    replaced={b['supersedes'] for _,b in finals}
    heads={(b['request_id'],b['attempt_number']):(i,b) for i,b in finals if i not in replaced}
    rows=[]
    for original in legacy_rows:
        row=dict(original);head=heads.get((row['request_id'],row['attempt_number']))
        if head:
            row.update(head[1]['usage']);row['usage_states']=head[1]['usage_states']
            row['source_event_id']=head[0];row['source_ref']=head[1]['source_ref']
            row['unresolved_conflict']=any(c.get('original_event_id')==head[0] for _,c in history(control,row['task_id'],'CONFLICT'))
            row['provider_request_id']=head[1]['provider_request_id'];row['run_id']=head[1]['run_id']
            row['phase']=head[1]['phase'];row['overlap']=head[1]['relations']
            for key in ('provider_id','model_id','billing_route'):
                if head[1].get(key) is not None:row[key]=head[1][key]
        else:
            if any(c.get('candidate',{}).get('request_id')==row['request_id'] and c.get('candidate',{}).get('attempt_number')==row['attempt_number'] for _,c in history(control,row['task_id'],'CONFLICT')):
                row.update({k:None for k in FIELDS});row['outcome']='UNALLOCATED'
            if any(b['request_id']==row['request_id'] and b['attempt_number']==row['attempt_number'] for _,b in events):
                row.update({k:None for k in FIELDS})
            row['usage_states']={k:'KNOWN' if row.get(k) is not None else 'UNKNOWN' for k in FIELDS}
            row['source_event_id']=None
        # Existing REAL cost is legacy reservation data, never a final monetary bill.
        row['legacy_budget_cost_state']=row.get('cost_state')
        row['cost_value']=None;row['cost_state']='UNKNOWN'
        price_reader=getattr(authority,'resolve_resource_price',None)
        price=price_reader(control.context,scope,{k:row.get(k) for k in ('request_id','attempt_number','provider_id','model_id','billing_route')}) if price_reader else None
        row['estimated_cost']=estimate(row,price,row['observed_at'])
        amounts=head[1]['resources'] if head else resource_values(None)
        row.update(amounts)
        rows.append(row)
    totals={}
    for name in FIELDS:
        known=[r[name] for r in rows if r.get(name) is not None]
        totals[name]={'known_subtotal':sum(known) if known else None,
          'unknown_count':sum(r['usage_states'][name]=='UNKNOWN' or r.get('unresolved_conflict',False) for r in rows),
          'not_supported_count':sum(r['usage_states'][name]=='NOT_SUPPORTED' for r in rows),
          'not_applicable_count':sum(r['usage_states'][name]=='NOT_APPLICABLE' for r in rows)}
    from task_finance_lifecycle import current_rule,trial_state
    rule=current_rule(control,task_id,authority,scope)
    estimates={}
    for row in rows:
        cost=row['estimated_cost']
        if cost:
            with localcontext() as ctx:
                ctx.prec=40
                estimates[cost['currency']]=estimates.get(cost['currency'],Decimal('0'))+decimal(cost['amount'])
    budgets=[b for _,b in history(control,task_id,'BUDGET')]
    notices=[{'budget_id':b['budget_id'],'version':b['version'],'currency':b['currency'],
      'budget_amount':b['amount'],'known_estimated_subtotal':str(estimates[b['currency']]) if b['currency'] in estimates else None,
      'state':'EXCEEDED_KNOWN_ESTIMATE' if b['currency'] in estimates and estimates[b['currency']]>decimal(b['amount']) else 'UNKNOWN_OR_NOT_EXCEEDED',
      'enforcement':'FACT_ONLY_NO_TASK_GATE'} for b in budgets]
    return {'task_id':task_id,'scope':scope,'resource_attempts':rows,'known_totals':totals,
      'unallocated_count':sum(r['outcome']=='UNALLOCATED' for r in rows),
      'budgets':[b for _,b in history(control,task_id,'BUDGET')],
      'budget_enforcement':'FACT_ONLY_NO_TASK_GATE','budget_notices':notices,
      'estimates_by_currency':{k:str(v) for k,v in estimates.items()},
      'bill_links':[b for _,b in history(control,task_id,'BILL_TASK_LINK')],
      'trial':trial_state(control,task_id,control.clock()),
      'usage_history':[{'event_id':i,**b} for i,b in events],
      'conflict_count':sum(len(history(control,tid,'CONFLICT')) for tid in included),
      'trial_notices':[b for _,b in history(control,task_id,'TRIAL_NOTICE')],
      'customer_billing':billing(rule,control.clock()),'customer_receivable':billing(rule,control.clock())['receivable'],
      'collected':None,'unit_resources':[{k:r.get(k) for k in ('request_id','attempt_number','credits','subscription_tokens','official_reported_cost','invoice_confirmed_cost')} for r in rows],'conversion':'NONE',
      'overlap':{'cached_tokens':'PER_SOURCE_CONTRACT','reasoning_tokens':'PER_SOURCE_CONTRACT'},
      'customer_rule_state':'CONNECTED' if rule else 'NOT_CONNECTED'}
