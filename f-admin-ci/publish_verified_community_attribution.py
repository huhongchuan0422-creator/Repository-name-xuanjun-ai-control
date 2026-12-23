"""Publish one proven historical F order into the original reporting index."""
import base64
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import runpy
import sqlite3
import stat
import subprocess
import sys
import tempfile
from urllib.request import urlopen


UNIT='xuanjun-community-f-0130.service'
ROOT=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
HEALTH='https://uk.wenwenwenyiyiyi.work/community-f-0130/community/health'
ASSET='https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/'
CHANNEL='COMMUNITY_ORDER_ATTRIBUTION_V1'
MONTH=timezone(timedelta(hours=8))


def healthy():
    status=subprocess.run(['/usr/bin/curl','-fsS','--max-time','4',HEALTH],
                          stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=5)
    return status.returncode==0


def option(argv,flag):
    return next((part.partition('=')[2] for part in argv if part.startswith(flag+'=')),None) or argv[argv.index(flag)+1]


def records(protected_catalog):
    path=Path(protected_catalog['F_ONBOARDING_COMMUNITY_DIRECTORY'])
    assert path.resolve()==path
    info=path.stat()
    assert stat.S_ISREG(info.st_mode) and info.st_uid==0 and not info.st_mode&0o022 and 0<info.st_size<=262144
    catalog=json.loads(path.read_bytes())
    assert catalog['version']==1 and catalog['tenant']==protected_catalog['F_ONBOARDING_COMMUNITY_TENANT']
    assert catalog['project']==protected_catalog['F_ONBOARDING_COMMUNITY_PROJECT']
    return catalog['records']


def work(mode,plan_path,keys_path,source_dir,code_path,catalog_path,journal_path):
    sys.path.insert(0,str(ROOT))
    import scripts
    scripts.__path__=[*scripts.__path__,str(Path(source_dir)/'scripts')]
    from scripts.community_mini_host_config import load_protected
    from scripts.pr122_customer_core import Center,canonical
    from contextlib import closing

    plan=load_protected(plan_path)
    config=load_protected(plan['application_config'])
    scene=config['scenes']['f-love-mall']
    project=scene['project']
    binding=plan['bindings'][scene['principal']]
    assert plan['principals'][scene['principal']]['role']=='CUSTOMER'
    assert binding['merchant_id']==binding['store_id']=='platform-love-mall'
    keys=load_protected(keys_path)
    api=runpy.run_path(code_path)
    center_file=Path(plan['center_root'])/'center.sqlite'
    orders_file=Path(plan['runtime_directory'])/'orders.sqlite'
    assert Path(config['stores']['center'])==center_file and Path(config['stores']['orders'])==orders_file
    for path in (center_file,orders_file):
        meta=path.stat()
        assert path.resolve()==path and stat.S_ISREG(meta.st_mode) and meta.st_uid==os.geteuid()
        assert not meta.st_mode&0o077

    with closing(sqlite3.connect(center_file.as_uri()+'?mode=rw',uri=True,timeout=5)) as database:
        database.row_factory=sqlite3.Row
        center=object.__new__(Center)
        center.db=database
        center.key_id=keys['active_key']
        center.keys={name:base64.b64decode(key,validate=True) for name,key in keys['keys'].items()}
        assert center.key_id in center.keys and all(len(key)==32 for key in center.keys.values())
        center.index_key,=database.execute("SELECT v FROM settings WHERE k='index_key'").fetchone()
        journal=Path(journal_path)
        with center.tx():
            if mode=='restore':
                receipt=json.loads(journal.read_bytes())
                assert receipt['project']==project
                row=database.execute('SELECT payload,active FROM links WHERE channel=? AND project=? AND subject_idx=?',
                                     (CHANNEL,project,receipt['key'])).fetchone()
                if row is not None:
                    assert row['active']==1 and hashlib.sha256(row['payload']).hexdigest()==receipt['digest']
                    changed=database.execute('DELETE FROM links WHERE channel=? AND project=? AND subject_idx=? AND payload=?',
                                              (CHANNEL,project,receipt['key'],row['payload']))
                    assert changed.rowcount==1
                return
            assert mode=='apply'
            approved,=tuple(item['id'] for item in json.loads(Path(catalog_path).read_bytes()) if item['name']=='社区1')
            realm=database.execute('SELECT * FROM projects WHERE id=?',(project,)).fetchone()
            prior=database.execute('SELECT payload FROM project_history WHERE project=? AND revision=1',(project,)).fetchone()
            assert realm['active']==1 and realm['tenant']==binding['tenant_id'] and realm['revision']==1
            assert realm['owner']=='system_community_platform' and prior[0]==realm['payload']
            registration=json.loads(center.decrypt(realm['payload'],'project:'+project))
            assert set(registration)=={'kind','source','title','requirements','authority_ref'}
            assert registration['kind']=='COMMUNITY_PLATFORM_REALM' and registration['source']=='OWNER_APPROVED_FIRST_INSTALL'
            assert registration['requirements']==[] and realm['authority_ref'] and registration['authority_ref']==realm['authority_ref']
            with closing(sqlite3.connect(orders_file.as_uri()+'?mode=ro',uri=True,timeout=4)) as orders:
                orders.execute('PRAGMA query_only=ON')
                orders.execute('BEGIN')
                matches=list(api['candidates'](center,orders,project))
                assert len(matches)==1
                identity,reference,owner,community,paid_at=matches[0]
                assert community==approved and datetime.fromtimestamp(paid_at,MONTH).strftime('%Y-%m')=='2026-12'
                key=api['index_key'](identity,reference)
                expected=dict(scope=identity,reference=reference,merchant_community_id=community)
                envelope=center.encrypt(canonical(expected),'merchant-order-community:'+key)
                receipt=dict(project=project,key=key,digest=hashlib.sha256(envelope).hexdigest())
                with journal.open('x',encoding='utf-8') as output:
                    json.dump(receipt,output)
                    output.flush()
                    os.fsync(output.fileno())
                changed=database.execute('INSERT INTO links VALUES(?,?,?,?,?,1)',(CHANNEL,key,owner,project,envelope))
                assert changed.rowcount==1
                saved=database.execute('SELECT payload FROM links WHERE channel=? AND project=? AND subject_idx=? AND active=1',
                                       (CHANNEL,project,key)).fetchone()
                assert json.loads(center.decrypt(saved[0],'merchant-order-community:'+key))==expected
                assert not list(api['candidates'](center,orders,project))


def release(revision,backfill_pin,requested_mode):
    global stage
    pid=int(subprocess.check_output(['/usr/bin/systemctl','show',UNIT,'-p','MainPID','--value'],timeout=5))
    assert pid>1
    proc=Path('/proc')/str(pid)
    uid,gid=proc.stat().st_uid,proc.stat().st_gid
    assert uid>0 and gid>0
    source_dir=(proc/'cwd').resolve(strict=True)
    argv=[os.fsdecode(value) for value in (proc/'cmdline').read_bytes().split(b'\0') if value]
    plan_path=option(argv,'--plan')
    keys_path=option(argv,'--center-keys')
    environment={}
    for item in (proc/'environ').read_bytes().split(b'\0'):
        key,sep,value=item.partition(b'=')
        if sep and key in (b'F_ONBOARDING_COMMUNITY_DIRECTORY',b'F_ONBOARDING_COMMUNITY_TENANT',b'F_ONBOARDING_COMMUNITY_PROJECT'):
            environment[os.fsdecode(key)]=os.fsdecode(value)
    approved=records(environment)
    plan=json.loads(Path(plan_path).read_bytes())
    inodes={'socket:['+line.split()[6]+']' for line in Path('/proc/net/unix').read_text().splitlines()
            if line.endswith(' '+plan['socket_path'])}
    assert any(os.readlink(fd) in inodes for fd in (proc/'fd').iterdir())
    assert healthy()
    # Use the interpreter already proven to load the original report-side dependencies.
    portal_socket='/run/xuanjun-community-preview/preview.sock'
    portal_inodes={'socket:['+line.split()[6]+']' for line in Path('/proc/net/unix').read_text().splitlines()
                   if line.endswith(' '+portal_socket)}
    portals=[]
    for item in Path('/proc').glob('[0-9]*'):
        try:
            if (item/'cwd').resolve()==ROOT and any(os.readlink(fd) in portal_inodes for fd in (item/'fd').iterdir()):
                portals.append(item)
        except OSError:
            continue
    [portal]=portals
    interpreter=Path(os.fsdecode((portal/'cmdline').read_bytes().split(b'\0',1)[0]))
    assert interpreter.is_absolute() and interpreter.resolve()==(portal/'exe').resolve()
    with urlopen(ASSET+revision+'/f-admin-ci/backfill_verified_community_order_attribution.py',timeout=6) as raw:
        code=raw.read(16385)
    assert len(code)<=16384 and hashlib.sha256(code).hexdigest()==backfill_pin
    vault=ROOT.parent/'f-order-attribution-rollbacks'
    vault.mkdir(mode=0o700,exist_ok=True)
    assert vault.resolve()==vault and vault.stat().st_uid==0 and stat.S_IMODE(vault.stat().st_mode)==0o700
    retained=vault/'dec-2026-community-one.json'
    with tempfile.TemporaryDirectory(prefix='f-order-attribution-',dir='/var/lib') as name:
        slot=Path(name)
        os.chown(slot,uid,gid)
        for filename,content in [('worker.py',Path(__file__).read_bytes()),('proof.py',code),
                                 ('catalog.json',json.dumps(approved,ensure_ascii=False).encode())]:
            path=slot/filename
            path.write_bytes(content)
            os.chown(path,uid,gid)
            path.chmod(0o600)
        journal=slot/'receipt.json'
        def command(mode):
            return subprocess.run(['/usr/bin/setpriv','--reuid',str(uid),'--regid',str(gid),'--clear-groups',
                str(interpreter),'-IB',str(slot/'worker.py'),'work',mode,plan_path,keys_path,str(source_dir),
                str(slot/'proof.py'),str(slot/'catalog.json'),str(journal)],cwd=ROOT,capture_output=True,timeout=18)
        if requested_mode=='restore':
            data=retained.read_bytes()
            journal.write_bytes(data)
            os.chown(journal,uid,gid)
            journal.chmod(0o600)
            assert command('restore').returncode==0
            assert healthy()
            print('F_PORTAL_CONTROLLER_HELPER report_formal_community_attribution_restored',flush=True)
            return
        assert requested_mode=='apply' and not retained.exists()
        stage=12
        try:
            outcome=command('apply')
            assert outcome.returncode==0 and journal.is_file() and journal.stat().st_size<2048
            assert int(subprocess.check_output(['/usr/bin/systemctl','show',UNIT,'-p','MainPID','--value'],timeout=4))==pid
            assert healthy()
            with retained.open('xb') as output:
                os.fchmod(output.fileno(),0o600)
                output.write(journal.read_bytes())
                output.flush()
                os.fsync(output.fileno())
        except BaseException:
            if journal.is_file():
                assert command('restore').returncode==0
                stage=13
            raise
    print('F_PORTAL_CONTROLLER_HELPER report_formal_community_one_2026_12_attribution_1',flush=True)


stage=1
if __name__=='__main__':
    try:
        if sys.argv[1]=='work':
            work(*sys.argv[2:])
        else:
            release(*sys.argv[1:])
    except Exception:
        print('F_ASSEMBLY_PHASE HANDOFF RuntimeError',stage,flush=True)
        raise SystemExit(1) from None
