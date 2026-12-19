import sys, json, socket, os, threading
from types import SimpleNamespace as NS
from unittest.mock import Mock
import community_mall_settings_bridge as bridge
from integrate_mall_admin import integrate

realm=dict(owner='system_community_platform',tenant='tenant',payload=b'',authority_ref='auth')
document=dict(kind='COMMUNITY_PLATFORM_REALM',source='OWNER_APPROVED_FIRST_INSTALL',authority_ref='auth',requirements=[])
db=Mock()
db.execute.return_value.fetchone.return_value=realm
scope=dict(tenant_id='tenant',merchant_id='platform-love-mall',store_id='platform-love-mall')
center=NS(db=db,decrypt=lambda *args:json.dumps(document))
identity=NS(center=center,scenes={'f-love-mall':dict(project='p',principal='customer')},runtime=NS(bindings={'customer':scope}))
actions=NS(bindings={},mall_refund_policy=lambda grant:dict(enabled_operations=[]))
app=NS(provider_actions=actions,identity=identity,commerce=NS(mall_refund_actions=actions,is_platform_mall=lambda p,s:s==scope))
binding=NS(application=app,settings_scene='f-love-mall')
review=Mock()
review.directory.return_value=dict(records=[],has_more=False)
sys.modules['scripts.community_refund_requests']=NS(RefundRequests=lambda commerce:review)
def run(actor,**changes):
    role=dict(kind='ROOT',uid=actor,project='p',tenant='tenant',revision=1)
    role.update(changes)
    return bridge.resolve_mall_grant(binding,actor,{},portal=role)
for actor in ('first','new-admin'):
    grant=run(actor)
    assert grant['user_id']==actor
    assert bridge._mall_refunds(binding,run,actor,'mall_refunds',{'after_id':''})['records']==[]
    try:
        bridge._mall_refunds(binding,run,actor,'mall_refund_approve',{'application_id':'test','expected_revision':1})
    except PermissionError:
        pass
    else:
        raise AssertionError('refund without payment policy')
assert not review.execute.called
for invalid in [dict(kind='DELEGATE'),dict(uid='other'),dict(project='other'),dict(tenant='other'),dict(revision=0)]:
    assert run('first',**invalid) is None
db.execute.return_value.fetchone.return_value=None
assert run('first') is None
db.execute.return_value.fetchone.return_value=realm
source="""FIELDS={
 'mall_payee_options':set(),
}
def dispatch(authority,uid,operation,params):
 if authority['kind']!='ROOT':raise Denied('ROOT_ADMIN_MANAGEMENT_REQUIRED')
 if operation in ('mall_payee_options','mall_payee_read','mall_payee_save'):
  return 'original'
"""
candidate=integrate(source)
namespace={'Denied':PermissionError}
exec(candidate,namespace)
assert namespace['dispatch']({'kind':'ROOT'},'user','mall_payee_options',{})=='original'
try:
    namespace['dispatch']({'kind':'DELEGATE'},'user','mall_refunds',{})
except PermissionError:
    pass
else:
    raise AssertionError('delegate accepted')
import os
os.environ['F_MALL_REFUND_REALMS']=json.dumps({'portal':['backoffice','platform'],'mall':['p','tenant']})
assert run('operator',project='backoffice',tenant='platform')['user_id']=='operator'
assert run('operator',project='backoffice',tenant='other') is None
assert run('operator',project='foreign',tenant='platform') is None
assert run('operator',project='backoffice',tenant='platform',kind='DELEGATE') is None
assert run('operator') is None
os.environ['F_MALL_REFUND_REALMS']='{}'
assert run('operator') is None
del os.environ['F_MALL_REFUND_REALMS']
print('SCOPED_PORTAL_TO_MALL_PASS')
print('PLATFORM_ROLE_SCOPE_PASS')