#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,os,re,subprocess,urllib.error,urllib.request
cfg=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
lines=cfg.splitlines(); hits=[]
for i,line in enumerate(lines):
    if not re.search(r'^\s*location\b.*(?:/downloads|downloads\\)',line): continue
    start=i-1
    while start>=0 and not lines[start].startswith('# configuration file '): start-=1
    block=[]
    for row in lines[i:i+14]:
        s=row.strip()
        if s!='}' and re.match(r'^(location|alias|root|try_files|return|index|proxy_pass|rewrite|include)\s',s):
            if not re.search(r'[$]http|token|secret|passwd|credential',s,re.I):block.append(s)
        if s=='}': break
    hits.append({'config':lines[start].removeprefix('# configuration file ').rstrip(':') if start>=0 else None,'directives':block})
http={}
for route in ('/downloads','/downloads/','/downloads/index.html','/en/downloads/'):
    try:
        with urllib.request.urlopen('https://xuanjunai.xin'+route,timeout=4) as r: http[route]=r.status
    except urllib.error.HTTPError as e: http[route]=e.code
    except OSError: http[route]=0
fd=os.open('/tmp/pr122-first-five-download-route.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o644)
with os.fdopen(fd,'w') as f:
    os.fchmod(f.fileno(),0o644);json.dump({'matches':hits,'http':http},f)
PY
