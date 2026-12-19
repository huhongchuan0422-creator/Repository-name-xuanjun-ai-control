import ast
import hashlib
import json
import sqlite3
from pathlib import Path
from types import SimpleNamespace

tree = ast.parse(Path('refund-ci/community_refund_requests.py').read_text())
source = next(node for node in tree.body if isinstance(node, ast.ClassDef) and node.name == 'RefundRequests')
messages = []
namespace = dict(hashlib=hashlib, canonical=lambda value: json.dumps(value).encode(),
                 valid_id=lambda value: value == 'application', notify=lambda *args: messages.append(args))
exec(compile(ast.Module(body=[source],type_ignores=[]),'candidate','exec'),namespace)
grant = dict(role='PLATFORM_OWNER',scope={'tenant_id':'test'},user_id='operator',project='test')
db = sqlite3.connect(':memory:')
db.execute('CREATE TABLE events(channel TEXT,event_id TEXT PRIMARY KEY, created INTEGER)')
center = SimpleNamespace(db=db, tx=lambda:db, now=lambda:42, audit=lambda *args:None)
record = dict(scope=grant['scope'],project='test',user_id='buyer',reference='order',application_id='application',
              amount_minor=1000,reason='damaged',status='APPROVED',revision=3,return_received_at=42)
def read(identity, project, kind, ref):
    if kind == 'ORDER':
        return dict(mall_payment_binding=True,fulfillment_state='COMPLETED')
    return record.copy()
def save(identity,project,uid,kind,ref,value,replace):
    record.update(value)
reviews = namespace['RefundRequests'](SimpleNamespace(center=center,_read=read,_save=save,is_platform_mall=lambda *args:True))
calls=[]
sent=[]
def dispatch(session,csrf,body):
    op=body['operation']
    calls.append(op)
    assert body['params']['request_id']=='application' and body['params']['reference']=='order'
    if op=='refund':
        if len(calls)==1:
            raise TimeoutError()
        assert body['params']['amount_minor']==1000
        sent.append(body['params']['request_id'])
        raise TimeoutError()
    if not sent:
        raise ValueError('PROVIDER_ACTION_NOT_FOUND')
    return {'status':'SUCCESS'}
actions=SimpleNamespace(_authorize=lambda *args:(grant,{}),dispatch=dispatch)
def invoke(op='execute_refund_application'):
    return reviews.execute(actions,None,None,'test',op,{'application_id':'application'})
try:
    invoke()
except TimeoutError:
    pass
assert not sent and record['status']=='EXECUTION_RESERVED'
try:
    invoke('query_refund_application')
except ValueError as error:
    assert str(error)=='PROVIDER_ACTION_NOT_FOUND'
assert not sent
try:
    invoke()
except TimeoutError:
    pass
assert sent==['application']
assert invoke()['status']=='SUCCESS'
assert invoke('query_refund_application')['status']=='SUCCESS'
assert record['status']=='COMPLETED' and len(messages)==1 and sent==['application']
print('INTERRUPTED_REFUND_RETRY_PASS')