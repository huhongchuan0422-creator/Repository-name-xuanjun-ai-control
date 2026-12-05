"""Source-only packaging helper, never installer or authority. No target imports/IO effects."""
import argparse,gzip,hashlib,io,json,os,stat,tarfile
from pathlib import Path,PurePosixPath
TARGET='31fcf3ef534b8f9ca0771566b6aaa8e01cabd272409ee151e01f8b2490a5710b'
BASE='1790a9f25b77945d4ccab1b2650c63da55f4650ba1632edfb196a68c6a189954'
sha=lambda b:hashlib.sha256(b).hexdigest()
def index(raw):
    value=json.loads(raw);out={}
    for row in value['files']:
        name=row['path'];p=PurePosixPath(name)
        if p.is_absolute() or any(x in ('','.','..') for x in name.split('/')) or name in out:raise ValueError('ORIGINAL_MANIFEST_PATH')
        out[name]=row
    return value,out

def difference(base_raw,target_raw):
    _,base=index(base_raw);_,target=index(target_raw)
    return sorted(p for p,row in target.items() if p not in base or (row['sha256'],row['size'])!=(base[p]['sha256'],base[p]['size'])),sorted(set(base)-set(target))

def source_bytes(root,name):
    # Only manifest-declared source directories; protected runtime/config/DB never collected.
    p=PurePosixPath(name)
    if name not in ('boot.py','CUSTOMER_MANIFEST.json') and p.parts[0] not in ('scripts','deploy','tests','clients','docs','.github','tools'):raise ValueError('SOURCE_NOT_DECLARED_CODE_SCOPE')
    path=root.joinpath(*p.parts)
    for part in (path,*path.parents):
        if part==root.parent:break
        if part.is_symlink():raise ValueError('SOURCE_SYMLINK')
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    with os.fdopen(fd,'rb') as f:
        st=os.fstat(f.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_size>8000000:raise ValueError('SOURCE_FILE')
        return f.read(8000001)

def collect(source,baseline,out):
    base_raw=baseline.read_bytes();raw=source_bytes(source,'CUSTOMER_MANIFEST.json')
    if sha(base_raw)!=BASE or sha(raw)!=TARGET:raise ValueError('EXACT_BASE_OR_SHANGHAI_MANIFEST_REQUIRED')
    _,rows=index(raw);needed,removed=difference(base_raw,raw);items={'CUSTOMER_MANIFEST.json':raw}
    for name in needed:
        b=source_bytes(source,name);row=rows[name]
        if sha(b)!=row['sha256'] or len(b)!=row['size']:raise ValueError('TARGET_SOURCE_HASH')
        items['delta/'+name]=b
    summary=dict(target_manifest_sha256=sha(raw),baseline_manifest_sha256=sha(base_raw),changed_or_added=needed,removed=removed,source_only=True,protected_inputs_collected=False,installed=False)
    items['SOURCE-DELTA-RECEIPT.json']=json.dumps(summary,indent=2).encode()
    with out.open('xb') as f:
        with gzip.GzipFile(fileobj=f,mode='wb',filename='',mtime=0) as gz:
            with tarfile.open(fileobj=gz,mode='w') as t:
                for name,b in sorted(items.items()):
                    i=tarfile.TarInfo(name);i.mode=0o600;i.size=len(b);i.mtime=0;t.addfile(i,io.BytesIO(b))
    return dict(archive=str(out),sha256=sha(out.read_bytes()),target_manifest_sha256=TARGET,delta_files=len(needed),removed_files=len(removed))

def reconstruct(baseline_tar,target_delta,out):
    with tarfile.open(baseline_tar) as t:
        raw=t.extractfile('customer-center/CUSTOMER_MANIFEST.json').read()
        if sha(raw)!=BASE:raise ValueError('EXACT_BASELINE_REQUIRED')
        _,base=index(raw);data={p:t.extractfile('customer-center/'+p).read() for p in base}
        for p,row in base.items():
            if sha(data[p])!=row['sha256'] or len(data[p])!=row['size']:raise ValueError('BASELINE_SOURCE_HASH')
    with tarfile.open(target_delta) as t:
        raw=t.extractfile('CUSTOMER_MANIFEST.json').read()
        if sha(raw)!=TARGET:raise ValueError('EXACT_SHANGHAI_REQUIRED')
        _,target=index(raw);needed,_=difference(json.dumps({'files':list(base.values())}).encode(),raw)
        for p in needed:data[p]=t.extractfile('delta/'+p).read()
    files={}
    for p,row in target.items():
        b=data[p]
        if sha(b)!=row['sha256'] or len(b)!=row['size']:raise ValueError('RECONSTRUCTED_TARGET_HASH')
        files[p]=b
    out.mkdir(parents=True,exist_ok=False)
    for p,b in files.items():
        q=out/p;q.parent.mkdir(parents=True,exist_ok=True);q.write_bytes(b)
    (out/'CUSTOMER_MANIFEST.json').write_bytes(raw)
    return dict(target_manifest_sha256=TARGET,verified_files=len(files),state='ORIGINAL_TARGET_RECONSTRUCTED_BEFORE_FIVE_DELTA',installed=False)

def main():
    p=argparse.ArgumentParser(description=__doc__);s=p.add_subparsers(dest='action',required=True)
    c=s.add_parser('collect');c.add_argument('--source',type=Path,required=True);c.add_argument('--baseline-manifest',type=Path,required=True);c.add_argument('--out',type=Path,required=True)
    c=s.add_parser('reconstruct');c.add_argument('--baseline-tar',type=Path,required=True);c.add_argument('--target-delta',type=Path,required=True);c.add_argument('--out',type=Path,required=True)
    a=p.parse_args();os.umask(0o077)
    value=collect(a.source,a.baseline_manifest,a.out) if a.action=='collect' else reconstruct(a.baseline_tar,a.target_delta,a.out)
    print(json.dumps(value))
if __name__=='__main__':main()
