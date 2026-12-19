import ast, hashlib, json, sys
from pathlib import Path
from types import SimpleNamespace as NS
from contextlib import nullcontext

def canonical(value):
    return json.dumps(value,sort_keys=True).encode()

def load(name, cls):
    tree=ast.parse(Path('refund-ci/'+name+'.py').read_text())
    target=next(n for n in tree.body if isinstance(n,ast.ClassDef) and n.name==cls)
    env=dict(hashlib=hashlib,json=json,re=__import__('re'),canonical=canonical,
             community_route=lambda path:lambda f:f,notify=lambda *a:None)
    exec(compile(ast.Module(body=[target],type_ignores=[]),name,'exec'),env)
    return object.__new__(env[cls])

scope=dict(tenant_id='t',merchant_id='platform-love-mall',store_id='platform-love-mall')
grant=dict(scope=scope,tenant='t',project='p',user_id='buyer')
original=dict(sp_mchid='provider',sub_mchid='1234560867',sp_appid='wx1234567890abcdef')
order=dict(reference='order',scope=scope,community_id=None,mall_payment_binding=original)
record=dict(reference='order',scope=scope,project='p',application_id='application',user_id='buyer',amount_minor=1000,revision=3,status='EXECUTION_RESERVED')
def read(s,p,k,ref):
    return {'ORDER':order,'REFUND_CURRENT':dict(application_id='application'),'REFUND_APPLICATION':record}[k].copy()
identity=NS(runtime=NS(bindings={'customer':scope}),authorize_order_read=lambda *a:None,_resolve=lambda *a:('buyer','p','customer'))
commerce=NS(identity=identity,is_platform_mall=lambda p,s:s==scope,_read=read,_save=lambda *a:record.update(a[5]))
provider=load('community_wechat_sp_actions','ProviderActions')
provider.reader=NS(_mchid='provider')
provider.commerce=commerce
provider.bindings={}
policy=provider.mall_refund_policy(grant)
assert policy['enabled_operations']==['REFUND'] and policy['refund_notify_url'] is None
actual=provider._order_policy(grant,policy,'order','REFUND')
assert actual['sub_mchid']==original['sub_mchid'] and actual['sp_appid']==original['sp_appid']
for key,bad in [('sub_mchid',''),('sp_mchid','x')]:
    old=original[key]
    original[key]=bad
    try:
        provider._order_policy(grant,policy,'order','REFUND')
    except PermissionError:
        pass
    else:
        raise AssertionError(key)
    original[key]=old
try:
    provider.mall_refund_policy(dict(grant,scope=dict(scope,store_id='other')))
except PermissionError:
    pass
else:
    raise AssertionError('merchant cross-scope')
provider.bindings[tuple(scope.values())]=dict(enabled_operations=[])
assert provider.mall_refund_policy(grant)['enabled_operations']==[]
provider.bindings.clear()
sys.modules['scripts.community_wechat_sp_actions']=NS(ProviderActionUnknown=RuntimeError)
requests=load('community_refund_requests','RefundRequests')
requests.commerce=commerce
requests.center=NS(tx=nullcontext,now=lambda:1000,audit=lambda *a:None)
def query(session,csrf,body,authorize):
    assert body==dict(workspace='f-love-mall',operation='query_refund',params=dict(reference='order',request_id='application'))
    assert authorize()[0]==grant
    return dict(reference='order',request_id='application',status='SUCCESS',provider_response_verified=True)
provider._dispatch=query
result=dict(reference='order',application=record.copy())
requests.refresh_mall_status('token','f-love-mall',result,provider)
assert result['application']['status']=='COMPLETED'
print('MALL_ORIGINAL_PAYMENT_AND_BUYER_QUERY_PASS')