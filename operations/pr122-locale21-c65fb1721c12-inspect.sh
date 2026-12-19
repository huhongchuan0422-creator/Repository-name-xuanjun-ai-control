#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import re,os,subprocess,json
from pathlib import Path
name='pr122-locale21-c65fb1721c12'
p=Path('/var/lib/xj-cloud-release-intake')/name
before=(p/'before').read_text()
after=(p/'after').read_text()
assert before==Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf').read_text()
want=set(re.findall(r'location = (/[\w./-]*) \{',after))-set(re.findall(r'location = (/[\w./-]*) \{',before))
d=subprocess.run(['/usr/sbin/nginx','-T'],capture_output=True,text=True,check=True).stdout
matches={}
for section in d.split('# configuration file '):
    for path,block in re.findall(r'location\s+=\s+(/[\w./-]*)\s*\{([^{}]*(?:\{[^{}]*\}[^{}]*)*)\}',section):
        if path not in want:continue
        key=section.split(':\n')[0].split('/')[-1][:45]
        row=matches.setdefault(key,dict(n=0,examples=[],root=0,proxy=0))
        row['n']+=1
        row['root']+=int('root ' in block or 'alias ' in block)
        row['proxy']+=int('proxy_pass' in block)
        if len(row['examples'])<3:row['examples'].append(path)
public=[x.strip() for x in before.splitlines() if re.match(r'\s*include /etc/nginx/pr122-minimal-cutover/[\w.-]+;',x)][:10]
fd=os.open('/tmp/'+name+'-rules.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as f:f.write(json.dumps(dict(stage='checked',state='map',status=matches,public=public))+'\n')
PY
