#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,pathlib,sqlite3,subprocess
service='xuanjun-customer-center.service'
def pid():
 return int(subprocess.check_output(['/usr/bin/systemctl','show',service,'-p','MainPID','--value']))
p=pid()
assert p>1
source=pathlib.Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_identity.py')
assert source.is_file() and source.resolve()==source
raw=source.read_bytes()
assert b'PR122_IDENTITY_AUTHORIZATION_V1' in raw
assert b'task.order.publish' not in raw and b'task.order.receipt' not in raw
assert hashlib.sha256(raw).hexdigest()=='5b2ac934db915193fc6e8930f5b59af43d17bd88ee3fbd5b8393d90f3cdbf6c0'
import ast
ops=source.with_name('pr122_customer_ops.py').read_text()
http=source.with_name('pr122_customer_http.py').read_text()
assert len([n for n in ast.parse(ops).body if getattr(n,'name',None)=='validate_runtime_contexts'])==1
assert 'identity_authorization' in ops and 'mail_provider_config' in ops
assert "if not allowed:raise Denied('LOGIN_ONLY_AUTH_SCOPE')" in http
assert 'if service_identity and int(length)>8192:' in http
fn,=[n for n in ast.parse(ops).body if getattr(n,'name',None)=='validate_runtime_contexts']
allow,=[n for n in ast.walk(fn) if isinstance(n,ast.Set) and 'identity_authorization' in [getattr(k,'value',None) for k in n.elts]]
node,=[n for n in fn.body if isinstance(n,ast.ImportFrom) and n.module=='scripts.pr122_customer_identity' and any(v.name=='boundary_from_config' for v in n.names)]
assert http.count("                        if not allowed:raise Denied('LOGIN_ONLY_AUTH_SCOPE')")==1
assert http.count("if service_identity and int(length)>8192:")==1
assert p==pid()
PY
