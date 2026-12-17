#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,os,re,subprocess
s=subprocess.run(['/usr/sbin/nginx','-T'],check=True,capture_output=True,text=True).stdout
out={}
for match in re.finditer(r'(?m)^# configuration file (.+):$',s):
    path=match[1]
    body=s[match.end():].split('\n# configuration file ',1)[0]
    if not (re.search(r'\bserver_name\b[^;]*\bxuanjunai\.xin\b',body) or re.search(r'\bdownloads\b',body,re.I) or '/var/www/wenwenwenyiyiyi.work/current/public' in body):continue
    rows=[]
    for line in body.splitlines():
        line=line.strip()
        if re.match(r'(server_name|listen|root|index|include|location|try_files|error_page)\s',line) and not re.search(r'credential|secret|token|passwd',line,re.I):
            rows.append(line[:240])
        elif 'downloads' in line and re.match(r'(return|alias|rewrite|deny)\s',line):
            rows.append(line[:240])
    out[path]=rows[:55]
fd=os.open('/tmp/pr122-first-five-vhost-map.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as f:
    os.fchmod(f.fileno(),0o644);json.dump(out,f)
PY
