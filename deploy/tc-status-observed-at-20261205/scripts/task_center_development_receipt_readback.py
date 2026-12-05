"""Internal status projection on the ALREADY AUTHORIZED service connection.
No database opener, runner, caller event selector, write or authorization path.
"""
import json,re,sqlite3
from native_development_executor import digest,execution_event,_execution_request
from native_sandbox_runner import CASES

RECEIPT_FIELDS=('schema','execution_id','candidate_sha256','code_commit','test_plan_sha256',
                'state','isolation','tests_executed','result_sha256')
DETAIL_FIELDS=('exit_code','stdout_sha256','stderr_sha256','host_checks','boundaries_enforced','pure_contract_audited')

class _EvidenceError(ValueError):pass

def _need(value,code):
    if not value:raise _EvidenceError(code)

def _project(db,task_id,attempt_id,plan):
    _need(isinstance(plan,str) and re.fullmatch('[0-9a-f]{64}',plan),'APPROVED_PLAN_NOT_BOUND')
    candidate_row=db.execute("SELECT event_id,kind,evidence_ref,payload_json FROM events WHERE task_id=? AND attempt_id=? AND kind='DEVELOPMENT_CANDIDATE' ORDER BY observed_at DESC,event_id DESC LIMIT 1",(task_id,attempt_id)).fetchone()
    _need(candidate_row is not None,'CANONICAL_CANDIDATE_NOT_AVAILABLE')
    candidate=json.loads(candidate_row['payload_json']);cid=digest(candidate)
    _need(isinstance(candidate,dict) and candidate_row['evidence_ref']==cid
          and candidate.get('task_id')==task_id and candidate.get('attempt_id')==attempt_id,'CANONICAL_CANDIDATE_BINDING_MISMATCH')
    eid=execution_event(candidate)
    def event(suffix,kind):
        row=db.execute('SELECT kind,evidence_ref,payload_json FROM events WHERE task_id=? AND attempt_id=? AND event_id=?',(task_id,attempt_id,eid+suffix)).fetchone()
        _need(row is not None,'CANONICAL_RECEIPT_NOT_AVAILABLE')
        value=json.loads(row['payload_json'])
        _need(isinstance(value,dict) and row['kind']==kind and row['evidence_ref']==digest(value),'CANONICAL_EVENT_HASH_MISMATCH')
        return value,row['evidence_ref']
    execution,eh=event('','DEVELOPMENT_EXECUTION');sandbox,sh=event(':sandbox-result','SANDBOX_RESULT')
    intent,ih=event(':intent','DEVELOPMENT_EXECUTION_INTENT');sandbox_intent,sih=event(':sandbox-intent','SANDBOX_INTENT')
    _need(isinstance(execution,dict) and execution.get('candidate_sha256')==cid,'CANONICAL_EXECUTION_BINDING_MISMATCH')
    receipt=execution.get('receipt');detail=sandbox.get('detail')
    _need(isinstance(receipt,dict) and set(receipt)==set(RECEIPT_FIELDS) and isinstance(detail,dict)
          and set(detail)==set(DETAIL_FIELDS),'CANONICAL_RECEIPT_SCHEMA_MISMATCH')
    _need(receipt==sandbox.get('receipt') and sandbox.get('state')==receipt['state'],'CANONICAL_DUAL_RECEIPT_MISMATCH')
    _need(type(receipt['schema']) is int and receipt['schema']==1 and receipt['execution_id']==cid
          and receipt['candidate_sha256']==cid and receipt['code_commit']==candidate.get('code_commit')
          and isinstance(receipt['code_commit'],str) and re.fullmatch('[0-9a-f]{40}',receipt['code_commit'])
          and receipt['test_plan_sha256']==plan and receipt['isolation']=='ISOLATED'
          and receipt['state'] in ('PASSED','FAILED'),'CANONICAL_RECEIPT_BINDING_MISMATCH')
    _need(receipt['result_sha256']==digest(detail),'CANONICAL_RESULT_HASH_MISMATCH')
    _need(intent==_execution_request(candidate,plan) and sandbox_intent=={'request_sha256':digest(intent),'test_plan_sha256':plan},'CANONICAL_INTENT_PLAN_MISMATCH')
    checks=detail['host_checks']
    _need(type(receipt['tests_executed']) is int and receipt['tests_executed']==10
          and len(CASES)==10 and isinstance(checks,list) and len(checks)==10
          and all(type(v) is bool for v in checks) and type(detail['exit_code']) is int
          and all(type(detail[k]) is bool for k in ('boundaries_enforced','pure_contract_audited')),'CANONICAL_FIXED_CHECKS_MISMATCH')
    _need(all(isinstance(detail[k],str) and re.fullmatch('[0-9a-f]{64}',detail[k]) for k in ('stdout_sha256','stderr_sha256')),'CANONICAL_STREAM_HASH_MISMATCH')
    _need((receipt['state']=='PASSED')==(detail['exit_code']==0 and detail['boundaries_enforced'] and detail['pure_contract_audited'] and all(checks)),'CANONICAL_RESULT_STATE_MISMATCH')
    return {'read_state':'AVAILABLE','receipt':{k:receipt[k] for k in RECEIPT_FIELDS},
            'detail':{k:detail[k] for k in DETAIL_FIELDS},'case_index_order':list(CASES),
            'evidence_sha256':{'candidate':cid,'execution':eh,'sandbox_result':sh,'intent':ih,'sandbox_intent':sih}}

def project_status_receipt(db,task_id,attempt_id,approved_plan):
    """Add evidence without changing old status success/authorization semantics.

    Latest canonical candidate in this task+attempt only; never a caller event ID.
    Missing or corrupt evidence is explicit, not a new deny of the old summary.
    """
    try:return _project(db,task_id,attempt_id,approved_plan)
    except _EvidenceError as exc:return {'read_state':'UNAVAILABLE','code':str(exc)}
    except (ValueError,TypeError,KeyError,IndexError,RecursionError):return {'read_state':'UNAVAILABLE','code':'CANONICAL_RECEIPT_SCHEMA_MISMATCH'}
    except sqlite3.Error:return {'read_state':'UNAVAILABLE','code':'CANONICAL_RECEIPT_STORAGE_UNAVAILABLE'}
