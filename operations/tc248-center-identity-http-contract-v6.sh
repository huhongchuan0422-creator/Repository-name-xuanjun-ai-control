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
http=source.with_name('pr122_customer_http.py')
assert http.resolve()==http and http.is_file()
src=http.read_text()
assert "service_identity=path==PREFIX+'api/authorization/consume'" in src
assert "if app.deployment_profile==LOGIN_ONLY:" in src
assert src.index("if not allowed:raise Denied('LOGIN_ONLY_AUTH_SCOPE')")<src.index('if service_identity:')
assert "if self.command!='POST':return self.reply(405,{'error':'POST_REQUIRED'})" in src
assert "if app.identity_boundary is None:raise Denied('IDENTITY_CALLER_TRUST')" in src
assert "return self.reply(200,app.identity_boundary.consume(center,body))" in src
assert "return self.reply(200,app.identity_boundary.issue(center,self.token(),self.headers.get('X-CSRF-Token',''),body))" in src
assert not any('order' in n.name.lower() for n in ast.walk(ast.parse(src)) if isinstance(n,ast.FunctionDef))
assert p==pid()
PY
