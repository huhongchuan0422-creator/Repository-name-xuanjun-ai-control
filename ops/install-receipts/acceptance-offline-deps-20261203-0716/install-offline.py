"""Offline wheel expansion to a new workspace-contained target. No imports of payload."""
import argparse, hashlib, json, os, pathlib, platform, stat, sys, sysconfig, zipfile
ap=argparse.ArgumentParser();ap.add_argument('--target',required=True);args=ap.parse_args()
root=pathlib.Path(__file__).resolve().parent
info=json.loads((root/'WHEEL-SOURCES.json').read_text())
assert sys.implementation.name=='cpython' and sys.version_info[:2]==(3,11)
assert platform.system()=='Linux' and platform.machine()=='x86_64'
assert sysconfig.get_config_var('SOABI')=='cpython-311-x86_64-linux-gnu'
libc,version=platform.libc_ver();assert libc=='glibc' and tuple(map(int,version.split('.')[:2]))>=(2,28)
target=pathlib.Path(args.target).resolve();cwd=pathlib.Path.cwd().resolve()
assert cwd in target.parents and not target.exists(), 'NEW_TARGET_MUST_BE_INSIDE_CURRENT_WORKSPACE_DIRECTORY'
rows=[]
for row in info['files']:
    f=root/row['file'];assert f.is_file() and hashlib.sha256(f.read_bytes()).hexdigest()==row['sha256']
    with zipfile.ZipFile(f) as z:
        for item in z.infolist():
            path=pathlib.PurePosixPath(item.filename)
            assert not path.is_absolute() and '..' not in path.parts and not (stat.S_ISLNK(item.external_attr>>16))
            assert not any(part.endswith('.data') for part in path.parts), 'UNSUPPORTED_WHEEL_LAYOUT'
    rows.append((row,f))
target.mkdir(mode=0o700)
for row,f in rows:
    with zipfile.ZipFile(f) as z:
        for item in z.infolist():
            out=target/item.filename
            if item.is_dir():out.mkdir(parents=True,exist_ok=True);continue
            out.parent.mkdir(parents=True,exist_ok=True);assert not out.exists(),'DUPLICATE_WHEEL_MEMBER'
            with open(out,'xb') as stream:stream.write(z.read(item))
            os.chmod(out,0o644)
print(json.dumps({'target':str(target),'offline':True,'system_site_changed':False,'packages':[{k:r[k] for k in ('name','version','sha256')} for r,f in rows]}))
