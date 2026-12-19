#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
"""Read-only V07 contract probe. Returns fixed booleans only; no source, IDs or paths."""
import ast,json,os,re,stat
from pathlib import Path

ENGINE=Path('/var/lib/xuanjun-project-publish/publish.py')
REG=Path('/etc/xj-shanghai-registered-publish')
FIELDS='project releases release id name source sha256 archive bundle package package_sha256 artifact artifact_sha256 path destination dest target file files assets root public_root base target_root webroot prefix route url url_prefix directory dir kind type mode owner group source_sha256 before before_sha256 after after_sha256 expected_sha256 current_sha256 rollback rollback_root backup allow_absent absent install package_path zip version status approved enabled active manifest entries incoming'.split()
METHODS='register register_project register_release load_registry operate plan verify validate install intake prepare'.split()
SITES={'cn':'767465c52e689f5e2c4d17135b15cebccc5e9f7e16891c181ee224796158ac1a',
       'global':'78855b1435951b01684d8f45df9bb59b5c7b72cde61b1f49b2ca8e629e884d19'}

def secure_read(path):
    if path.resolve()!=path or path.is_symlink():raise ValueError()
    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as inp:
        st=os.fstat(inp.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=0 or st.st_mode&0o022 or st.st_size>1000000:
            raise ValueError()
        return inp.read(1000001)


d={}
engine=secure_read(ENGINE)
d['engine']=sha(engine)
tree=ast.parse(engine)
literal=[n.value for n in ast.walk(tree) if isinstance(n,ast.Constant) and isinstance(n.value,str)]
d['registry_top']=any(str(REG) in v for v in literal)
d['rules']=[k for k in ['.json','.zip','registered-incoming','project','release','target','files','base','package_sha256','plan','apply','staging','registered','root','current','incoming','sha256','payload','manifest','rollback'] if any(k in v for v in literal)]
d['functions']=[n.name for n in tree.body if isinstance(n,ast.FunctionDef) and re.fullmatch('[a-zA-Z_]{1,30}',n.name)][:28]
d['modes']={}
d['features']={}
d['incomplete']={}
def count(reason):d['incomplete'][reason]=d['incomplete'].get(reason,0)+1
for parent,dirs,names in os.walk(REG,followlinks=False):
 for n in names:
  if not n.endswith('.json'):count('non_json');continue
  p=Path(parent)/n
  try:
   obj=json.loads(secure_read(p))
   if not isinstance(obj,dict) or type(obj.get('project'))!=str or not isinstance(obj.get('releases'),dict):count('alternate');continue
   k=lambda x:type(x).__name__
   d['modes'][oct(stat.S_IMODE(p.stat().st_mode))]=True
   f=d['features']
   f['filename_matches']=f.get('filename_matches',True) and n==obj['project']+'.json'
   f['nested']=f.get('nested',False) or Path(parent)!=REG
   f['absolute_target']=f.get('absolute_target',True) and str(obj.get('target','')).startswith('/')
   for v in obj['releases'].values():
    if not isinstance(v,dict):count('notdict');continue
    xs=v.get('files')
    f['files_'+k(xs)]=True
    if xs and type(xs) in (dict,list):
     x=next(iter(xs.values() if isinstance(xs,dict) else xs))
     f['members_'+k(x)]=True
     if type(x)==dict:d['memberfields']=[y for y in x if y in FIELDS]
     if type(x)==str:f['hex']=bool(re.fullmatch('[a-f0-9]{64}',x))
  except Exception as e:count(type(e).__name__)
d['already_staged']={site:(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')).is_file() for site,digest in SITES.items()}
fd=os.open('/tmp/xj-sh-capacity-furnformat-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY