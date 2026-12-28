#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import re,os,json,ast,pwd,subprocess,hashlib,shutil,fnmatch
from pathlib import Path
app=Path('/usr/local/lib/xuanjun-customer-center/scripts')
def read(p):
 assert p.resolve()==p and p.is_file() and p.stat().st_size<10000000
 return p.read_bytes()
def pid():
 return int(subprocess.check_output(['systemctl','show','xuanjun-customer-center.service','-p','MainPID','--value']))
i=pid()
assert i>1
cmd=(Path('/proc')/str(i)/'cmdline').read_bytes().decode().split(chr(0))
d={'entry':[],'symbols':[],'routes':{},'stable':False}
for j,x in enumerate(cmd):
 if j and cmd[j-1]=='-m' and re.fullmatch(r'(scripts\.)?pr122_customer_\w+',x):d['entry'].append(x)
 elif re.fullmatch(r'[a-zA-Z0-9_-]+\.py',Path(x).name):d['entry'].append(Path(x).name)
def nginx():
 return subprocess.check_output([shutil.which('nginx') or '/usr/sbin/nginx','-T'],stderr=subprocess.DEVNULL,timeout=10).decode()
s=nginx()
parts=re.split(r'(?m)^# configuration file ([^:\n]+):\s*$',s)
files=dict(zip(parts[1::2],parts[2::2]))
root=next(iter(files))
def expand(k,stack):
 if k in stack:return ''
 def inc(m):
  v=m[1].strip("'\"")
  if not v.startswith('/'):v=str(Path(root).parent/v)
  return '\n'.join(expand(f,stack+[k]) for f in files if fnmatch.fnmatchcase(f,v))
 return re.sub(r'\binclude\s+([^;\s]+)\s*;',inc,re.sub(r'(?m)#.*$','',files[k]))
full=expand(root,[])
def blocks(s,pattern):
 for m in re.finditer(pattern,s):
  depth=1
  for b in re.finditer(r'[{}]',s[m.end():]):
   depth+=1 if b[0]=='{' else -1
   if not depth:
    yield m[1].strip(),s[m.end():m.end()+b.start()]
    break
up=dict(blocks(full,r'\bupstream\s+(\w+)\s*\{'))
def clean(x):
 x=x.strip("'\"")
 if re.fullmatch(r'(?:https?://)?(?:unix:/(?:var/)?run/[\w./-]+:?|(?:localhost|127\.0\.0\.1)(?::\d+)?|[a-zA-Z_][\w-]*)(?:/[\w./-]*)?',x):return x
 return 'REDACTED_OR_DYNAMIC'
for _,server in blocks(full,r'\b(server)\s*\{'):
 if not any('xuanjunai.xin' in x.split() for x in re.findall(r'\bserver_name\s+([^;]+);',server)):continue
 if not re.search(r'\blisten\s+[^;]*\b443\b',server):continue
 loc=list(blocks(server,r'\blocation\s+([^;{}]+)\{'))
 for suffix in ('workspace','checklist/_read_only_probe'):
  uri='/customer/center/api/'+suffix
  exact=[(k,v) for k,v in loc if k.split()==['=',uri]]
  prefix=[(k,v) for k,v in loc if k.split()[-1].startswith('/') and uri.startswith(k.split()[-1]) and not k.startswith(('~','='))]
  choice=exact or sorted(prefix,key=lambda x:-len(x[0]))[:1]
  if not exact and not (choice and choice[0][0].startswith('^~')):
   for k,v in loc:
    if not k.startswith('~'):continue
    try:
     if re.search(k.lstrip('~* '),uri,re.I if k.startswith('~*') else 0):choice=[('REGEX',v)];break
    except re.error:continue
  for k,v in choice:
   row=['EXACT' if exact else 'FALLBACK']
   if k!='REGEX' and re.fullmatch(r'/(?:[\w/-]+)?',k.split()[-1]):row.append(k.split()[-1])
   for dest in re.findall(r'\bproxy_pass\s+([^;\s]+)',v):
    row.append(clean(dest))
    name=re.sub(r'^https?://','',dest).split('/')[0]
    for target in re.findall(r'\bserver\s+([^;\s]+)',up.get(name,'')):row.append(clean(target))
   row+=['RETURN_'+x for x in re.findall(r'\breturn\s+(\d+)',v)]
   if 'rewrite ' in v:row.append('REWRITE')
   d['routes'].setdefault(suffix,[]).append(row)
d['stable']=i==pid() and s==nginx()
# Exit 96 + bitset, from current paths only. No customer reads or credentials returned.
runtime_path=Path('/proc')/str(i)/'root/run/credentials/xuanjun-customer-center.service/runtime.json'
runtime=json.loads(read(runtime_path.resolve(strict=True)))
profile=runtime.get('deployment_profile')
assert profile in ('FULL','ACCOUNT_GEO_TRIAL_V1')
manifest=json.loads(read(app.parent/'CUSTOMER_MANIFEST.json'))
index={r['path']:r for r in manifest['files']}
def current(n):
 raw=read(app.parent/n)
 r=index[n]
 return r['size']==len(raw) and r['sha256']==hashlib.sha256(raw).hexdigest()
checked=current('scripts/pr122_customer_http.py') and current('scripts/pr122_customer_ops.py')
def shared(route):
 rows=d['routes'].get(route,[])
 return len(rows)==1 and rows[0][:3]==['FALLBACK','/customer/center/','http://unix:/run/xuanjun-customer-api/http.sock:'] and 'REWRITE' not in rows[0]
def shares(route):
 rows=d['routes'].get(route,[])
 return shared(route) or (len(rows)==1 and rows[0][:3]==['FALLBACK','/customer/center/','http://unix:/run/xuanjun-customer-api/http.sock'] and 'REWRITE' not in rows[0])
names=('workspace','checklist/_read_only_probe')
bits=(1 if profile=='ACCOUNT_GEO_TRIAL_V1' else 0)|(2 if shares(names[0]) else 0)|(4 if shares(names[1]) else 0)|(8 if checked and d['stable'] else 0)
raise SystemExit(96+bits)
PY
