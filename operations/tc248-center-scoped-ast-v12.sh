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
"""Isolated PR122 extension. No implicit caller, no general identity service on login hosts."""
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
    import ast
    fn,=[n for n in ast.parse(ops).body if getattr(n,'name',None)=='validate_runtime_contexts']
    allow,=[n for n in ast.walk(fn) if isinstance(n,ast.Set) and 'identity_authorization' in [getattr(k,'value',None) for k in n.elts]]
    allow.elts.append(ast.Constant('order_authorization'))
    ops=once(ops,ast.get_source_segment(ops,allow),ast.unparse(allow))
    node,=[n for n in fn.body if isinstance(n,ast.ImportFrom) and n.module=='scripts.pr122_customer_identity' and any(v.name=='boundary_from_config' for v in n.names)]
    lines=ops.splitlines(True)
    lines.insert(node.end_lineno,"""    if 'order_authorization' in runtime or 'order_authorization' in config:
        if (config.get('initialization_mode') is not None or
                canonical(config.get('order_authorization'))!=canonical(runtime.get('order_authorization'))):
            raise Denied('ORDER_RUNTIME_BINDING')
        for src in (config,runtime):
            if not getattr(boundary_from_config(src),'orders_only',False):raise Denied('ORDER_ONLY')
""")
    ops=''.join(lines)
    hook="                        if not allowed:raise Denied('LOGIN_ONLY_AUTH_SCOPE')"
    http=once(http,hook,"""                        order_post=(self.command=='POST' and getattr(app.identity_boundary,'orders_only',False)
                            and path in (PREFIX+'api/authorization',PREFIX+'api/authorization/consume'))
                        if not allowed and not order_post:raise Denied('LOGIN_ONLY_AUTH_SCOPE')""")
    http=once(http,'if service_identity and int(length)>8192:',"if (service_identity or path==PREFIX+'api/authorization') and int(length)>8192:")
    for name,s in [('http',http),('ops',ops),('identity',identity)]:
        compile(s,name,'exec')
    return http,ops,identity

import base64
def source(k):
 return (root/'scripts'/('pr122_customer_'+k+'.py')).read_text(encoding='utf-8')
http,ops,ident=adapt_order_only(source('http'),source('ops'),patched)
def module(k,text):
 name='scripts.pr122_customer_'+k
 m=types.ModuleType(name)
 m.__file__=str(root/'scripts'/('pr122_customer_'+k+'.py'))
 sys.modules[name]=m
 exec(compile(text,m.__file__,'exec'),m.__dict__)
 return m
auth=module('identity',ident)
ops=module('ops',ops)
httpmod=module('http',http)
from scripts.pr122_customer_profile import LOGIN_ONLY
key=secrets.token_bytes(32)
cfg=dict(deployment_profile=LOGIN_ONLY,keys={},active_key='v1',providers={'smtp':{'ready':True}},order_authorization={'uk':dict(key=base64.b64encode(key).decode(),audience='scheduler',operations={op:['OWNER'] for op in auth.ORDER_OPS})})
assert ops.validate_runtime_contexts(cfg,cfg)
assert auth.boundary_from_config(cfg).orders_only
for invalid in ('community.access','crm.customer.read'):
 bad=json.loads(json.dumps(cfg))
 bad['order_authorization']['uk']['operations']={invalid:['OWNER']}
 try:ops.validate_runtime_contexts(bad,bad)
 except PermissionError:pass
 else:raise AssertionError
assert auth.boundary_from_config({}) is None
PY
