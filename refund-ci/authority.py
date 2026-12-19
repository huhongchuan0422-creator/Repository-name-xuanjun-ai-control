import sys
from collections import namedtuple
from types import SimpleNamespace as NS
from unittest.mock import Mock
from community_mall_settings_bridge import _mall_refunds

Principal = namedtuple('Principal','role tenant_id')
scope = dict(tenant_id='tenant', merchant_id='mall',store_id='mall')
principal = Principal('PLATFORM_OWNER','tenant')
grant = dict(role=principal.role,user_id='operator',project='p',scope=scope,tenant='tenant',
             principal=principal,project_roles=('OWNER',))
mapped = dict(role='PLATFORM_OWNER',user_id='system_community_platform',portal_actor='operator',project='p',scope=scope)
policy = dict(enabled_operations=['REFUND'])
grants = {'registered':grant}
actions = NS(operations=NS(grants=grants),center=object(),runtime=NS(bindings={principal:scope}),
             bindings={('tenant','mall','mall'):policy})
binding = NS(application=NS(provider_actions=actions,commerce=object()))
reviewer = Mock()
reviewer.directory.return_value=dict(records=[],has_more=False)
lookup = Mock(return_value=({'tenant':'tenant'},'OWNER',None))
sys.modules['scripts.community_admin_route_gate']=NS(community_project=lookup)
sys.modules['scripts.community_refund_requests']=NS(RefundRequests=lambda commerce:reviewer)
def run():
    return _mall_refunds(binding,lambda actor:mapped,'operator','mall_refunds',{'after_id':''})
def denied():
    before=reviewer.directory.call_count
    try:
        run()
    except PermissionError:
        assert reviewer.directory.call_count==before
        return
    raise AssertionError('Unexpected access')
assert run()['records']==[]
assert lookup.call_args.args[1]=='operator'
for field,bad in [('user_id','system_community_platform'),('user_id','other'),('tenant','other'),
                  ('project','other'),('role','MERCHANT_ADMIN'),('scope',dict(scope,store_id='other'))]:
    grants['registered']=dict(grant,**{field:bad})
    denied()
grants.clear()
denied()
grants['registered']=grant
policy['enabled_operations']=[]
denied()
policy['enabled_operations']=['REFUND']
lookup.side_effect=PermissionError('revoked')
denied()
print('SCOPED_REFUND_AUTH_PASS')