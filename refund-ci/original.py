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
import sqlite3
from unittest.mock import Mock
from cryptography.hazmat.primitives.asymmetric import rsa, padding
from cryptography.hazmat.primitives import hashes, serialization
import base64, secrets, urllib.request, urllib.parse
from scripts.community_wechat_sp_verification import verify_signed_body, _json
provider._call.__globals__.update(base64=base64, secrets=secrets, urllib=__import__('urllib'),
    padding=padding,hashes=hashes,verify_signed_body=verify_signed_body,_json=_json)
sys.modules['scripts.community_provider_bills']=NS(signed_bill_evidence=None,retain_bill_evidence=lambda *args:None)
key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
reader=provider.reader
reader._public=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo)
reader._private=key
reader._kid='PUB_KEY_ID_TEST'
reader._serial='test'
reader._clock=lambda:1000
payload=dict(sub_mchid='1234560867',out_trade_no='trade',out_refund_no='refund',amount={'currency':'CNY','total':1000,'refund':1000})
intent=dict(kind='REFUND',payload=payload,reference='order',provider_reference='refund',transaction_id='123',request_hash='hash',request_id='application')
response=dict(refund_id='12345',out_refund_no='refund',transaction_id='123',out_trade_no='trade',amount=payload['amount'],status='PROCESSING',channel='ORIGINAL')
def send(req):
    assert req.method=='POST' and json.loads(req.data)==payload
    raw=canonical(response)
    sig=key.sign(b'1000\nnonce\n'+raw+b'\n',padding.PKCS1v15(),hashes.SHA256())
    return {'Wechatpay-Serial':reader._kid,'Wechatpay-Timestamp':'1000','Wechatpay-Nonce':'nonce','Wechatpay-Signature':base64.b64encode(sig).decode()},raw
reader._fetch=send
db=sqlite3.connect(':memory:')
provider.center=NS(tx=lambda:db,now=lambda:1000,audit=Mock())
provider._load=lambda k:intent.copy()
provider._save=lambda k,value:intent.update(value)
def accept():
    body,digest=provider._call('POST','/v3/refund/domestic/refunds',payload)
    return provider._accept(None,None,'mall',grant,actual,'key','lock',intent,body,digest,lambda:(grant,policy))
assert accept()['status']=='PROCESSING'
assert intent['wechat_refund_id']=='12345'
for field,bad in [('sub_mchid','other'),('transaction_id','wrong'),('out_trade_no','wrong'),('refund_id','98765'),('out_refund_no','other'),('amount',dict(payload['amount'],refund=99))]:
    old=response.get(field)
    response[field]=bad
    try:
        accept()
    except ValueError:
        pass
    else:
        raise AssertionError(field)
    if old is None:
        del response[field]
    else:
        response[field]=old
print('SIGNED_WECHAT_REFUND_RESPONSE_PASS')