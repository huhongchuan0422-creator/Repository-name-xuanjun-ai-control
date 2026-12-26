#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import hashlib,json,os
from pathlib import Path
p=Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_http.py')
raw=p.read_bytes()
assert hashlib.sha256(raw).hexdigest()=='729a5a24f93f8be7df67977344bd38a74f40a08ca917186398b71672bec56fe9'
rows=raw.decode().splitlines(keepends=True)
i,=[i for i,l in enumerate(rows) if l.startswith('    server=CustomerUnixServer(str(path),App(') and l.rstrip().endswith('.handler())')]
app=rows[i].strip().removeprefix('server=CustomerUnixServer(str(path),').removesuffix('.handler())')
rows[i]=("    from scripts import enterprise_web\n"
         "    import os as enterprise_environment\n"
         f"    app = {app}\n"
         "    enabled = enterprise_environment.environ.get('XJ_ENTERPRISE_WEB') == '1'\n"
         "    server = CustomerUnixServer(str(path), enterprise_web.handler(app, enabled=enabled))\n")
overlay=''.join(rows)
compile(overlay,'enterprise-preview','exec')
out=Path('/tmp/pr122-locale21-enterprise-compile-r1.jsonl')
with out.open('x') as f:
 f.write(json.dumps(dict(stage='checked',items=[dict(compiles=True,digest=hashlib.sha256(overlay.encode()).hexdigest())]))+'\n')
os.chmod(out,0o644)
PY
