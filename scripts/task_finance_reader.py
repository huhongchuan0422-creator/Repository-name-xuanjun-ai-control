"""Read-only accounting view over the original DB and original authority.
The session/identity is supplied by the existing authenticated HTTP service.
"""
import time
from task_finance_metering import binding,project


def readback(control,task_id):
    own=not control.db.in_transaction
    if own:control.db.execute('BEGIN')
    try:return _readback(control,task_id)
    finally:
        if own:control.db.rollback()


def _readback(control,task_id):
    _,root_scope=binding(control,task_id,read=True)
    candidates=[x['task_id'] for x in control.db.execute('''WITH RECURSIVE family(task_id) AS (
      SELECT task_id FROM gateway_task_metadata WHERE tenant_id=? AND task_id=?
      UNION SELECT t.task_id FROM tasks t JOIN family f ON t.parent_task_id=f.task_id
      JOIN gateway_task_metadata g ON g.task_id=t.task_id AND g.tenant_id=?)
      SELECT task_id FROM family''',(control.tenant_id,task_id,control.tenant_id))]
    scopes={};partial=False
    for candidate in candidates:
        try:
            _,resolved=binding(control,candidate,read=True)
            if any(resolved[k]!=root_scope[k] for k in ('customer_id','project_id')):
                partial=True;continue
            scopes[candidate]=resolved
        except (ValueError,KeyError):partial=True
    rows=[]
    for visible,scope in scopes.items():
        selected=[dict(x) for x in control.db.execute('''SELECT
      r.task_id,r.attempt_id,r.role_id,t.parent_task_id,g.project_id,
      a.request_id,a.attempt_number,a.provider_id,a.model_id,
      a.input_tokens,a.output_tokens,a.cached_tokens,a.reasoning_tokens,
      a.cost_state,a.cost_value,a.cost_basis,a.currency,a.price_version,
      a.billing_route,a.outcome,a.observed_at
      FROM model_usage_attempts a JOIN model_requests r
      ON r.tenant_id=a.tenant_id AND r.request_id=a.request_id
      JOIN tasks t ON t.task_id=r.task_id
      JOIN gateway_task_metadata g ON g.tenant_id=r.tenant_id AND g.task_id=r.task_id
      WHERE a.tenant_id=? AND r.task_id=? ORDER BY a.request_id,a.attempt_number''',
          (control.tenant_id,visible))]
        for row in selected:
            row.update({k:scope[k] for k in ('customer_id','assistant_id','mapping_ref')})
        rows.extend(selected)
    value=project(control,task_id,rows)
    value.update(included_task_ids=sorted(scopes),family_scope_state='PARTIAL_OR_UNAVAILABLE' if partial else 'AUTHORIZED',
      aggregation_basis='UNIQUE_REQUEST_ATTEMPT_NOT_REQUEST_SUMMARIES')
    return value


def period_read_only(db,session_context,authority,start,until,clock=time.time):
    import math
    from task_finance_metering import FIELDS
    if not all(type(x) in (int,float) and math.isfinite(x) for x in (start,until)) or not 0<=start<until:
        raise ValueError('FINANCE_PERIOD_REQUIRED')
    resolver=getattr(authority,'finance_task_scope',None)
    if resolver is None:raise ValueError('FINANCE_PERIOD_SCOPE_NOT_CONNECTED')
    task_ids=resolver(dict(session_context),start,until)
    if not isinstance(task_ids,(list,tuple)) or any(not isinstance(t,str) for t in task_ids):
        raise ValueError('FINANCE_PERIOD_SCOPE_REQUIRED')
    own=not db.in_transaction
    if own:db.execute('BEGIN')
    try:
        unique={};bill_ids=set()
        for task in set(task_ids):
            view=read_only(db,session_context,authority,task,clock)
            bill_ids.update(link['bill_id'] for link in view['bill_links'])
            for row in view['resource_attempts']:
                if start<=row['observed_at']<until:
                    unique[(row['request_id'],row['attempt_number'])]=row
        groups={}
        for row in unique.values():groups.setdefault((row['customer_id'],row['project_id']),[]).append(row)
        result=[]
        for (customer,project),rows in sorted(groups.items()):
            totals={name:{'known_subtotal':sum(r[name] for r in rows if r.get(name) is not None) if any(r.get(name) is not None for r in rows) else None,
              'unknown_count':sum(r['usage_states'][name]=='UNKNOWN' or r.get('unresolved_conflict',False) for r in rows)} for name in FIELDS}
            result.append({'customer_id':customer,'project_id':project,'attempt_count':len(rows),'usage':totals})
        return {'period':{'from':start,'until':until},'resource_groups':result,
          'associated_bill_ids':sorted(bill_ids),'basis':'UNIQUE_REQUEST_ATTEMPT','conversion':'NONE'}
    finally:
        if own:db.rollback()


def read_only(db,session_context,authority,task_id,clock=time.time):
    class MetadataContext:
        def __init__(self):
            self.db=db;self.context=dict(session_context);self.tenant_id=session_context['tenant_id']
            self.gateway=self;self.finance_metadata_authority=authority;self.clock=clock
        def assert_task_context(self,context,task):
            if context['tenant_id']!=self.tenant_id or db.execute(
              'SELECT 1 FROM gateway_task_metadata WHERE tenant_id=? AND task_id=?',
              (self.tenant_id,task)).fetchone() is None:raise ValueError('TASK_NOT_VISIBLE')
    return readback(MetadataContext(),task_id)
