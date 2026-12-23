#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import pathlib,subprocess,stat,sys
p=pathlib.Path
def enabled(unit):
 return subprocess.run(['systemctl','is-active','--quiet',unit]).returncode==0
if not enabled('xuanjun-customer-center.service'):sys.exit(30)
if subprocess.run(['/usr/sbin/nginx','-t'],capture_output=True).returncode:sys.exit(31)
result=0
for bit,path in [(1,'/usr/local/lib/xuanjun-enterprise-api/boot.py'),(2,'/etc/xuanjun-enterprise-api/enterprise-runtime.json'),(4,'/run/xuanjun-enterprise-api/http.sock'),(8,'/etc/systemd/system/xuanjun-enterprise-api.service')]:
 if p(path).exists():result+=bit
if enabled('xuanjun-enterprise-api.service'):result+=16
if b'location = /customer/center/api/enterprise ' in subprocess.check_output(['/usr/sbin/nginx','-T'],stderr=subprocess.DEVNULL):result+=32
if result!=63:sys.exit(100+result)
PY