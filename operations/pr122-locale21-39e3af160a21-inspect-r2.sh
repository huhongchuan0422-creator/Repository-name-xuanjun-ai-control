#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import re,os,json,subprocess,collections,ipaddress,urllib.request
from pathlib import Path
cfg=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,check=True,timeout=20).stdout.decode()
v=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
d={}
for scope,s in [('host',v),('all',cfg)]:
 s=re.sub(r'(?m)^\s*#.*','',s)
 d[scope]={k:len(re.findall(p,s,re.M|re.I)) for k,p in [('bot','OAI-SearchBot|GPTBot|Googlebot|bingbot|ChatGPT-User'),('ua',r'^\s*(?:if|map).*?\$http_user_agent'),('limit',r'^\s*limit_(?:req|conn)\s'),('reject',r'^\s*return\s+(?:429|444|503)\b')]}
try:
 with urllib.request.urlopen('https://openai.com/searchbot.json',timeout=8) as r:
  nets=[ipaddress.ip_network(y) for x in json.load(r)['prefixes'] for k,y in x.items() if k in ('ipv4Prefix','ipv6Prefix')]
except Exception:nets=[]
d['ranges_available']=bool(nets)
d['logs']=[]
files=dict(re.findall(r'(?m)^\s*access_log\s+(/var/log/nginx/[\w.-]+)\s+(\w+)',v))
files.setdefault('/var/log/nginx/access.log','combined')
for file,fmt in files.items():
 p=Path(file)
 if p.is_symlink() or not p.is_file():continue
 desc=re.search(r'log_format\s+'+re.escape(fmt)+r'\s+([^;]+);',cfg)
 attr=fmt=='combined' or (bool(desc) and all(k in desc[1] for k in ['$remote_addr','$request','$http_user_agent']))
 n=collections.Counter();hits=collections.Counter()
 with p.open('rb') as f:
  f.seek(max(0,p.stat().st_size-4000000))
  for line in f:
   n['lines']+=1
   if b'OAI-SearchBot' not in line:continue
   n['mentions']+=1
   m=re.match(rb'^(\S+) .*?"(?:GET|HEAD) (/|/zh-cn/about/brand-platform|/robots.txt|/sitemap.xml)(?:\?[^ ]*)? HTTP/[^"]+" (\d{3}) \S+ "[^"]*" "[^"]*OAI-SearchBot',line)
   if not m or not attr:continue
   try:ip=ipaddress.ip_address(m[1].decode())
   except ValueError:continue
   if not any(ip in net for net in nets):continue
   hits[m[3].decode()]+=1
 d['logs'].append([file!='/var/log/nginx/access.log',attr,dict(n),dict(hits)])
fd=os.open('/tmp/pr122-locale21-39e3af160a21-crawlers.jsonl',os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW|os.O_WRONLY,0o644)
with os.fdopen(fd,'w') as o:
 os.fchmod(fd,0o644)
 o.write(json.dumps(dict(stage='checked',state='coverage',status=d))+'\n')
PY
