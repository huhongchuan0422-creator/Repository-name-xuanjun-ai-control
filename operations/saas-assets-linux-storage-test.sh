#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,pwd,os,json,zipfile,tempfile,subprocess
archive=Path('/srv/xj-shanghai-publish/registered-incoming/ops-cca7790f174610a49ade8523efac4ed94f2e9de1e1ffc9fb5a4ba148a688fbee.zip')
assert hashlib.sha256(archive.read_bytes()).hexdigest()=='cca7790f174610a49ade8523efac4ed94f2e9de1e1ffc9fb5a4ba148a688fbee'
with tempfile.TemporaryDirectory(prefix='saas-assets-linux-',dir='/var/tmp') as temp,zipfile.ZipFile(archive) as z:
    folder=Path(temp)
    manifest=json.loads(z.read('manifest.json'))
    assert set(z.namelist())==set(manifest)|{'manifest.json'}
    user=pwd.getpwnam('xuanjun-customer')
    os.chown(folder,user.pw_uid,user.pw_gid)
    data=folder/'data'
    data.mkdir(mode=0o700)
    os.chown(data,user.pw_uid,user.pw_gid)
    for name,digest in manifest.items():
        p=folder/name
        raw=z.read(name)
        assert p.parent==folder and hashlib.sha256(raw).hexdigest()==digest
        p.write_bytes(raw)
        os.chown(p,user.pw_uid,user.pw_gid)
    command=['/usr/sbin/runuser','-u',user.pw_name,'--','/usr/bin/python3','-B']
    env={'PATH':'/usr/bin:/bin','LANG':'C.UTF-8','XJ_ASSET_LIBRARY_DATA':str(data)}
    r=subprocess.run(command+['-m','unittest','test_asset_library_store','test_asset_library_center'],cwd=temp,env=env,capture_output=True,timeout=25)
    if r.returncode or b'Ran 7 tests' not in r.stderr:raise SystemExit(131)
    proof="""from asset_library_center import private_store
from asset_library_store import AssetLibrary
from test_asset_library_store import PNG
scope=dict(key='asset-library',tenantId='tenant-fixture',projectId='project-fixture',principalId='buyer-fixture',revision=1)
with private_store() as db:
    asset=AssetLibrary(db,lambda _:scope).register('fixture','image/png','generated','owned',PNG)
with private_store() as db:
    engine=AssetLibrary(db,lambda _:scope)
    assert engine.read(asset['asset_id'])[1]==PNG
    engine.withdraw(asset['asset_id'])
with private_store() as db:
    assert AssetLibrary(db,lambda _:scope).search()['items']==[]
"""
    r=subprocess.run(command+['-c',proof],cwd=temp,env=env,capture_output=True,timeout=25)
    if r.returncode:raise SystemExit(132)
    saved=data/'assets.sqlite'
    assert saved.stat().st_uid==user.pw_uid and saved.stat().st_mode&0o077==0
PY
