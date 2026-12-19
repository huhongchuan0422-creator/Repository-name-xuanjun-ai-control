#!/bin/bash
set -eu
/usr/bin/systemd-run --wait --pipe --collect --quiet -p DynamicUser=yes -p PrivateTmp=yes -p PrivateNetwork=yes -p ProtectHome=yes -p ProtectSystem=strict -p NoNewPrivileges=yes -p CapabilityBoundingSet= -p 'InaccessiblePaths=/etc/xuanjun-customer-center /var/lib/xuanjun-customer-center' -p RuntimeMaxSec=35 /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sys,hashlib,json,hmac,types,tempfile,secrets,http.client,threading
from pathlib import Path
from http.server import HTTPServer
root=Path('/usr/local/lib/xuanjun-customer-center')
sys.path.insert(0,str(root))
src=(root/'scripts/pr122_customer_identity.py').read_bytes()
assert hashlib.sha256(src).hexdigest()=='5b2ac934db915193fc6e8930f5b59af43d17bd88ee3fbd5b8393d90f3cdbf6c0'
"""Apply only to the PR122 identity source. No new callers or default permissions."""
def adapt(source):
    def change(old,new):
        nonlocal source
        if source.count(old)!=1:raise ValueError('IDENTITY_LAYOUT_CHANGED')
        source=source.replace(old,new)
    change("OPERATIONS = {'community.access', 'crm.customer.read'}",
           "ORDER_OPS = {'task.order.publish','task.order.receipt'}\nOPERATIONS = {'community.access', 'crm.customer.read'} | ORDER_OPS")
    change("                need(op in OPERATIONS", """                if op in ORDER_OPS:
                    need(roles==['OWNER'] and set(item['operations'])<=ORDER_OPS,'ORDER_ROLE_REQUIRED')
                need(op in OPERATIONS""")
    change("            signed = {'payload': result,", """            if scope['operation'] in ORDER_OPS:
                row, current_role, data = c.project(p['user_id'],p['project_id'],roles=('OWNER',))
                need(current_role==role=='OWNER' and row['owner']==p['user_id']
                     and data['verified_entity'] is True and row['revision']==project['revision']
                     and (row['tenant'],row['customer'],row['id'],row['authority_ref'])==
                         (data['tenant'],data['customer'],data['id'],data['contract_ref']),'ORDER_SCOPE')
                parts=['pr122-order-v1',row['tenant'],row['customer'],row['id'],row['authority_ref'],row['owner']]
                result['order_ref']=data['order_ref']
                result['authority_scope']=hashlib.sha256(canonical(parts)).hexdigest()
            signed = {'payload': result,""")
    compile(source,'pr122_customer_identity.py','exec')
    return source

patched=adapt(src.decode())
assert hashlib.sha256(patched.encode()).hexdigest()=='5c840c38c4f926ebf4e551a07151caa6992d617a93225964a1669d5556d5e896'
def adapt_order_only(http,ops,identity):
    def once(src,old,new):
        if src.count(old)!=1:raise ValueError('PR122_ORDER_LAYOUT')
        return src.replace(old,new)
    identity=once(identity,"    value = config.get('identity_authorization')","""    dedicated=config.get('order_authorization')
    value=config.get('identity_authorization')
    if dedicated is not None:
        need(value is None and config.get('initialization_mode') is None,'ORDER_PROFILE_CONFLICT')
        value=dedicated""")
    identity=once(identity,'    return Boundary(callers)',"""    boundary=Boundary(callers)
    if dedicated is not None:
        need(all(set(row['operations'])<=ORDER_OPS for row in boundary.callers.values()),'ORDER_ONLY')
        boundary.orders_only=True
    return boundary""")
    hook="if not allowed:raise Denied('LOGIN_ONLY_AUTH_SCOPE')"
    http=once(http,hook,"""if not allowed and not (self.command=='POST' and getattr(app.identity_boundary,'orders_only',False) and path in (PREFIX+'api/authorization',PREFIX+'api/authorization/consume')):raise Denied('LOGIN_ONLY_AUTH_SCOPE')""")
    http=once(http,'if service_identity and int(length)>8192:',"if (service_identity or path==PREFIX+'api/authorization') and int(length)>8192:")
    return http,identity
http_src,patched=adapt_order_only((root/'scripts/pr122_customer_http.py').read_text(),None,patched)
web=types.ModuleType('web')
exec(http_src,web.__dict__)
App,COOKIE,PREFIX=web.App,web.COOKIE,web.PREFIX
auth=types.ModuleType('isolated_identity')
exec(patched,auth.__dict__)
from scripts.pr122_customer_core import Center,canonical
from scripts.pr122_customer_profile import LOGIN_ONLY,FULL
with tempfile.TemporaryDirectory() as d:
 keys={'v1':secrets.token_bytes(32)}
 def factory():return Center(Path(d)/'data',keys,'v1',mail_ready=True)
 c=factory()
 auth.install(c)
 email='owner@example.com'
 password=secrets.token_urlsafe(24)
 c.register(email,password)
 r=c.db.execute("SELECT * FROM outbox WHERE kind='VERIFY'").fetchone()
 code=json.loads(c.decrypt(r['payload'],'outbox:'+r['id']))['token']
 c.verify(code,password,email=email)
 who=c.login(email,password)
 uid=who['user_id']
 now=c.now()
 secret=secrets.token_bytes(32)
 project=dict(id='project-a',tenant='tenant-a',customer='customer-a',owner_email=email,contract_ref='contract-a',order_ref='order-a',title='private',verified_entity=True,requirements=[],reviewer_emails=[])
 data=dict(revision=1,expires=now+3600,projects=[project])
 c.import_authority(dict(payload=data,signature=hmac.new(secret,canonical(data),hashlib.sha256).hexdigest()),secret)
 m=dict(schema=auth.MAPPING_SCHEMA,mapping_id='link',version=1,status='ACTIVE',user_id=uid,tenant_id='tenant-a',project_id='project-a',domestic_customer_id='cust',confirmed_by='operator',issued_unix=now,expires_unix=now+300)
 proofs={}
 for field,kind in auth.EVIDENCE.items():
  raw=canonical(dict(schema='PR122_IDENTITY_EVIDENCE_V1',kind=kind,verified=True,expires_unix=now+300,confirmed_by='operator',**{n:m[n] for n in auth.SUBJECT}))
  proofs[field]=raw
  m[field]=dict(ref=field,sha256=hashlib.sha256(raw).hexdigest())
 auth.import_mapping(c,dict(payload=m,signature=auth.signature(secret,auth.MAPPING_SCHEMA,m)),secret,['operator'],proofs.__getitem__)
 key=secrets.token_bytes(32)
 import base64
 boundary=auth.boundary_from_config(dict(order_authorization={'uk':dict(key=base64.b64encode(key).decode(),audience='scheduler',operations={op:['OWNER'] for op in auth.ORDER_OPS})}))
 app=App(factory,None,'https://xuanjunai.xin',Path(d),deployment_profile=LOGIN_ONLY,identity_boundary=boundary)
 with HTTPServer(('127.0.0.1',0),app.handler()) as server:
  th=threading.Thread(target=server.serve_forever,daemon=True);th.start()
  def call(path,body,status):
   conn=http.client.HTTPConnection('127.0.0.1',server.server_port,timeout=4)
   headers={'Host':'xuanjunai.xin','Content-Type':'application/json'}
   if not path:headers.update({'Cookie':COOKIE+'='+who['token'],'Origin':'https://xuanjunai.xin','X-CSRF-Token':who['csrf']})
   conn.request('POST',PREFIX+'api/authorization'+path,canonical(body),headers)
   res=conn.getresponse()
   assert res.status==status
   return json.loads(res.read())
  for op in sorted(auth.ORDER_OPS):
   p=dict(schema=auth.SCHEMA,request_id=secrets.token_hex(16)+'.'+secrets.token_hex(32),caller='uk',audience='scheduler',user_id=uid,tenant_id='tenant-a',project_id='project-a',operation=op,issued_unix=now,expires_unix=now+30)
   app.identity_boundary=None
   call('',p,403)
   app.identity_boundary=boundary
   grant=call('',p,200)
   assert grant.pop('store_authorized') is False
   doc=dict(payload=grant,signature=auth.signature(key,auth.CONSUME_PATH,grant))
   reply=call('/consume',doc,200)
   assert reply['signature']==auth.signature(key,auth.SCHEMA+':response',reply['payload'])
   assert reply['payload']['order_ref']=='order-a'
   assert reply['payload']['authority_scope']==hashlib.sha256(canonical(['pr122-order-v1','tenant-a','customer-a','project-a','contract-a',uid])).hexdigest()
   call('/consume',doc,403)
  server.shutdown();th.join(3)
 c.db.close()
PY
