#!/usr/bin/env bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import hashlib,pwd,os,json,zipfile,tempfile,subprocess
archive=Path('/srv/xj-shanghai-publish/registered-incoming/ops-7ac082053f10e5ee0dc4beaf837e1f03757d5443ee8a8a2fa88959c10eecaf7d.zip')
assert hashlib.sha256(archive.read_bytes()).hexdigest()=='7ac082053f10e5ee0dc4beaf837e1f03757d5443ee8a8a2fa88959c10eecaf7d'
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
    env={'PATH':'/usr/bin:/bin','LANG':'C.UTF-8','XJ_CRM_FOLLOWUP_DATA':str(data)}
    r=subprocess.run(command+['-m','unittest','test_customer_followup_store','test_customer_followup_center','test_asset_library_center'],cwd=temp,env=env,capture_output=True,timeout=25)
    if r.returncode or b'Ran 9 tests' not in r.stderr:raise SystemExit(131)
    proof="""from asset_library_center import private_store
from customer_followup_store import Followups
scope=dict(key='customer-consulting-followup',tenantId='tenant-fixture',projectId='project-fixture',principalId='buyer-fixture',revision=1)
args=('XJ_CRM_FOLLOWUP_DATA','followups.sqlite')
with private_store(*args) as db:
    api=Followups(db,lambda _:scope,lambda:100)
    customer=api.add_customer('合成客户','张**','服务中')
    lead=api.add_consultation(customer['id'],'电话','联验需求','新线索')
    api.follow(lead['id'],'a'*32,1,'已沟通','跟进','2027-01-20T10:45+08:00')
with private_store(*args) as db:
    api=Followups(db,lambda _:scope,lambda:100)
    assert api.consultation(lead['id'])['notes'][0]['note']=='已沟通'
    api=Followups(db,lambda _:dict(scope,projectId='foreign'),lambda:100)
    assert not api.list_customers()['items']
"""
    r=subprocess.run(command+['-c',proof],cwd=temp,env=env,capture_output=True,timeout=25)
    if r.returncode:raise SystemExit(132)
    saved=data/'followups.sqlite'
    assert saved.stat().st_uid==user.pw_uid and saved.stat().st_mode&0o077==0
PY
