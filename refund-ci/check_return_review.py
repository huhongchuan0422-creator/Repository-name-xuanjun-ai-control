import ast
from contextlib import nullcontext
from pathlib import Path
from types import SimpleNamespace

tree = ast.parse(Path('refund-ci/community_refund_requests.py').read_text())
source = next(node for node in tree.body if isinstance(node, ast.ClassDef) and node.name == 'RefundRequests')
scope = {'valid_id': lambda value: value == 'application', 'notify': lambda *args: None}
exec(compile(ast.Module(body=[source], type_ignores=[]), 'refund_candidate', 'exec'), scope)
review = object.__new__(scope['RefundRequests'])
grant = dict(role='PLATFORM_OWNER', scope={'tenant_id': 'test'}, user_id='operator', project='test')
record = dict(application_id='application', reference='order', scope=grant['scope'], project='test', user_id='buyer', status='SUBMITTED', revision=1)
writes = []
def read(identity, project, kind, ref):
    if kind == 'ORDER':
        return dict(mall_payment_binding=True, fulfillment_state='COMPLETED')
    return record.copy()
def save(identity, project, user, kind, ref, updated, replace):
    record.update(updated)
    writes.append(updated)
review.center = SimpleNamespace(tx=nullcontext, now=lambda: 42, audit=lambda *args: None)
review.commerce = SimpleNamespace(_read=read, _save=save, is_platform_mall=lambda project, identity: True)
def rejected(expected, action, **params):
    try:
        review.review(grant, action, dict(application_id='application', **params))
    except expected:
        return
    raise AssertionError(action)
rejected(PermissionError, 'refund_decide', expected_revision=1, decision='APPROVED', opinion='approved')
rejected(ValueError, 'mall_return_receive', expected_revision=1)
pending = review.review(grant, 'mall_return_approve', dict(application_id='application', expected_revision=1, return_instructions='Return to the approved location'))
assert pending['status'] == 'AWAITING_RETURN'
params = dict(application_id='application', expected_revision=2)
received = review.review(grant, 'mall_return_receive', params)
assert received['status'] == 'APPROVED' and received['return_received_at'] == 42
record['status'] = 'EXECUTION_RESERVED'
assert review.review(grant, 'mall_return_receive', params)['status'] == 'EXECUTION_RESERVED'
assert len(writes) == 2
rejected(ValueError, 'mall_return_receive', expected_revision=1)
print('RETURN_REVIEW_BEHAVIOR_OK')
record.update(status='SUBMITTED',revision=1)
record.pop('return_received_at',None)
record.pop('return_received_by',None)
record.pop('return_receipt_from_revision',None)
decision=dict(application_id='application', expected_revision=1,decision='REJECTED',opinion='Please provide a reason')
rejected_record=review.review(grant,'refund_decide',decision)
assert rejected_record['status']=='REJECTED'
assert rejected_record['opinion']==decision['opinion']
try:
    review.review(grant,'refund_decide',decision)
except ValueError:
    pass
else:
    raise AssertionError('duplicate rejection')
print('RETURN_REJECTION_OK')