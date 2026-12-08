#!/usr/bin/env python3
"""Stage one exact F revision after the original V1 60/60 verifier. No network."""
import hashlib,json,os,pathlib,re,stat,sys,zipfile
ARCH="738aa53ec26452eda3c38c1ce9b124fb55a9b1ea9f8ff3a5e3e4d2256b1d3b70"
MAN="6fb38202fef87c4681bc8770a29cf984ef96349f744351a8d0168f0254046da1"
FILE="pages/profile/index.js"
BEFORE="54123ae6dc27a9f6d4a83de60d28a040f6c67d6819b5f2ff2cb426d1ba8d0128"
AFTER="d2d1f4a7d7ad48202a4785d179d9111df323fe2cff740f17bc8ba10581c1fe5c"
VERSION="0.13.1"
sha=lambda b:hashlib.sha256(b).hexdigest()
def ensure(ok, why):
    if not ok:raise ValueError(why)
def read_regular(p):
    ensure(stat.S_ISREG(p.lstat().st_mode),'NOT_REGULAR_FILE')
    return p.read_bytes()
def verify_tree(root, expected):
    actual={}
    for p in root.rglob('*'):
        mode=p.lstat().st_mode
        ensure(stat.S_ISDIR(mode) or stat.S_ISREG(mode),'UNEXPECTED_TYPE')
        if stat.S_ISREG(mode):
            actual[p.relative_to(root).as_posix()]=sha(p.read_bytes())
    ensure(actual==expected,'EXACT_TREE_MISMATCH')
def amend(root,files,candidate):
    ensure(len(files)==60 and files.get(FILE)==BEFORE,'BASELINE_PIN_MISMATCH')
    verify_tree(root,files)
    data=read_regular(candidate)
    ensure(sha(data)==AFTER,'AMENDMENT_PIN_MISMATCH')
    target=root/FILE
    temp=target.with_name(target.name+'.f0131.tmp')
    with temp.open('xb') as f:f.write(data)
    os.replace(temp,target)
    expected={**files,FILE:AFTER}
    verify_tree(root,expected)
    return expected
def main():
    zpath,root,candidate=map(pathlib.Path,sys.argv[1:])
    ensure(sha(read_regular(zpath))==ARCH,'ORIGINAL_ARCHIVE_MISMATCH')
    with zipfile.ZipFile(zpath) as z:
        names=[i for i in z.namelist() if i.rsplit('/',1)[-1]=='F-PREPARED-MANIFEST.json']
        ensure(len(names)==1,'ORIGINAL_MANIFEST_COUNT')
        manifest=z.read(names[0]);ensure(sha(manifest)==MAN,'ORIGINAL_MANIFEST_MISMATCH')
        files=json.loads(manifest)['files']
    ensure(all(not name.startswith('/') and '..' not in name.split('/') and re.fullmatch('[0-9a-f]{64}',digest) for name,digest in files.items()),'UNSAFE_MANIFEST')
    expected=amend(root,files,candidate)
    digest=sha(json.dumps(expected,sort_keys=True,separators=(',',':')).encode())
    if os.getenv('F0131_PREPARED_MAP'):
        with pathlib.Path(os.environ['F0131_PREPARED_MAP']).open('x') as out:out.write(json.dumps(expected,sort_keys=True,separators=(',',':')))
    print(json.dumps(dict(status='F0131_VERIFIED_ONLY',version=VERSION,base_archive_sha256=ARCH,source_count=60,changed=[FILE],prepared_tree_sha256=digest,network_calls=0,upload_allowed=False,run_id=os.getenv('GITHUB_RUN_ID'))))
if __name__=='__main__':main()
