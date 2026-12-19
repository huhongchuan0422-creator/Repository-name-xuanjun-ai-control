import base64, json, sqlite3, sys, os
from types import SimpleNamespace as NS
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

def canonical(value):
    return json.dumps(value,sort_keys=True,separators=(',',':')).encode()
notifications=[]
sys.modules['scripts.pr122_customer_core']=NS(canonical=canonical)
sys.modules['scripts.community_merchant_contract']=NS(scope=lambda s:tuple(s.values()),valid_id=lambda s:bool(s),payment_amount=None)
sys.modules['scripts.community_customer_profile']=NS(notify=lambda *args:notifications.append(args))
sys.modules['scripts.community_wechat_sp_actions']=NS(ProviderActions=NS)
from scripts.community_order_store import connect
from scripts.community_refund_notifications import RefundNotifications

orders=connect()
orders.execute("INSERT INTO orders VALUES('t','m','s','order',1000,'CNY','SUCCESS','tx')")
evidence=canonical(dict(source='WECHAT_SIGNED_ORDER_QUERY',transaction_id='tx',body_sha256='a'*64))
orders.execute("INSERT INTO order_events VALUES('paid','t','m','s','order','PENDING','SUCCESS',?)",(evidence,))
orders.commit()
db=sqlite3.connect(':memory:')
db.execute('CREATE TABLE links(channel,subject_idx,user_id,project,payload,active,UNIQUE(channel,subject_idx))')
center=NS(db=db,tx=lambda:db,now=lambda:1000,idx=lambda s:s,encrypt=lambda v,a:v,decrypt=lambda v,a:v,audit=lambda *args:None)
key=rsa.generate_private_key(public_exponent=65537,key_size=2048)
reader=NS(_mchid='sp',_kid='PUB_KEY_ID_TEST',_public=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo))
api_key=AESGCM.generate_key(bit_length=256)
application=dict(reference='order',user_id='buyer',status='EXECUTION_RESERVED',revision=4)
commerce=NS(_read=lambda *args:application.copy(),_save=lambda *args:application.update(args[5]))
amount=dict(total=1000,refund=1000,currency='CNY')
saved=dict(kind='REFUND',scope=dict(tenant_id='t',merchant_id='m',store_id='s'),payload=dict(sub_mchid='sub',out_trade_no='trade',amount=amount),transaction_id='tx',actor_user_id='reviewer',project='p',reference='order',request_id='application')
actions=NS(center=center,reader=reader,runtime=NS(demo=NS(db=orders)),commerce=commerce,_load=lambda k:saved.copy(),_save=lambda k,r:saved.update(r))
handler=RefundNotifications(actions,api_key)
def callback(event_id,status='SUCCESS',merchant='sub'):
    data=dict(out_refund_no='r',refund_status=status,sp_mchid='sp',sub_mchid=merchant,out_trade_no='trade',transaction_id='tx',amount=amount)
    nonce=os.urandom(6).hex()
    encrypted=AESGCM(api_key).encrypt(nonce.encode(),canonical(data),b'')
    raw=canonical(dict(event_type='REFUND.'+status,id=event_id,resource_type='encrypt-resource',resource=dict(algorithm='AEAD_AES_256_GCM',nonce=nonce,ciphertext=base64.b64encode(encrypted).decode())))
    signature=key.sign(b'1000\nabc\n'+raw+b'\n',padding.PKCS1v15(),hashes.SHA256())
    return {'Wechatpay-Serial':reader._kid,'Wechatpay-Timestamp':'1000','Wechatpay-Nonce':'abc','Wechatpay-Signature':base64.b64encode(signature).decode()},raw
def denied(headers,raw):
    try:
        handler.receive(headers,raw)
    except ValueError:
        return
    raise AssertionError('invalid event accepted')
headers,raw=callback('e1')
denied(headers,raw+b' ')
denied(*callback('wrong',merchant='other'))
assert application['status']=='EXECUTION_RESERVED' and not notifications
for event in [(headers,raw),(headers,raw),callback('e2')]:
    assert handler.receive(*event)['accepted']
denied(*callback('e3','CLOSED'))
assert application['status']=='COMPLETED' and application['revision']==5
assert len(notifications)==1
assert orders.execute("SELECT COUNT(*) FROM order_events WHERE to_state='REFUNDED'").fetchone()[0]==1
print('SIGNED_CALLBACK_REPLAY_PASS')