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

def inspect_code(raw):
    tree=ast.parse(raw)
    result={}
    for node in ast.walk(tree):
        if isinstance(node,ast.Str) and node.s in FIELDS:
            result['field_'+node.s]=True
        if isinstance(node,ast.FunctionDef) and node.name in METHODS:
            result['def_'+node.name]=True
    return result

def leaves(obj):
    if type(obj)==dict:
        for k,v in obj.items():
            yield k
            yield from leaves(v)
    elif type(obj)==list:
        for item in obj:yield from leaves(item)
    elif type(obj)==str:yield obj

def unique(pairs):
    if len(dict(pairs))!=len(pairs):raise ValueError()
    return dict(pairs)

def scan(entries):
    result={'incomplete':False,'recognized':False}
    for site in SITES:
        for kind in ('path','paired','package','ambiguous'):
            result[site+'_'+kind]=False
    for raw in entries:
        try:
            entry=json.loads(raw,object_pairs_hook=unique)
            if type(entry)!=dict or type(entry.get('releases'))!=dict or not entry.get('project'):
                result['incomplete']=True
                continue
            result['recognized']=True
            for k in entry:
                if k in FIELDS:result['project_'+k]=True
            common=list(leaves({k:v for k,v in entry.items() if k!='releases'}))
            for rel in entry['releases'].values():
                if type(rel)!=dict:
                    result['incomplete']=True
                    continue
                for k in rel:
                    if k in FIELDS:result['release_'+k]=True
                parts=list(leaves(rel))
                for site,sha in SITES.items():
                    path='/home-living/'+site
                    linked=any(v.rstrip('/').endswith(path) or path+'/' in v for v in common+parts)
                    exact=any(s.lower() in (sha,'sha256:'+sha) for s in parts)
                    result[site+'_path']|=linked
                    result[site+'_package']|=exact
                    if linked and exact:
                        result[site+'_ambiguous']|=result[site+'_paired']
                        result[site+'_paired']=True
        except (ValueError,TypeError,RecursionError):
            result['incomplete']=True
    return result

def secure_read(path):
    if path.resolve()!=path or path.is_symlink():raise ValueError()
    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as inp:
        st=os.fstat(inp.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_uid!=0 or st.st_mode&0o022 or st.st_size>1000000:
            raise ValueError()
        return inp.read(1000001)

def inspect_host():
    out={'engine_ok':False,'registry_ok':False}
    try:
        out.update(inspect_code(secure_read(ENGINE)))
        out['engine_ok']=True
    except Exception:pass
    try:
        if REG.resolve()!=REG or not REG.is_dir():raise ValueError()
        def entries():
            def fail(exc):raise ValueError()
            for parent,dirs,names in os.walk(REG,onerror=fail,followlinks=False):
                if any((Path(parent)/d).is_symlink() for d in dirs):yield b''
                for name in names:
                    if not name.endswith('.json'):
                        yield b''
                        continue
                    try:yield secure_read(Path(parent)/name)
                    except (ValueError,OSError):yield b''
        out.update(scan(entries()))
        out['registry_ok']=True
    except Exception:pass
    return out

d=inspect_host()
assert all(type(v)==bool for v in d.values())
fd=os.open('/tmp/xj-sh-capacity-furnfields-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY