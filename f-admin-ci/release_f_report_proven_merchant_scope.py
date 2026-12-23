"""Publish the F report reader's original merchant affiliation check."""

import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import stat
import subprocess
import tempfile


ROOT=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
PORTAL_SOCKET='/run/xuanjun-community-preview/preview.sock'


def read_environment(process, names):
    entries=(process/'environ').read_bytes().split(b'\0')
    allowed={name.encode() for name in names}
    return {os.fsdecode(k):os.fsdecode(v) for k,sep,v in (x.partition(b'=') for x in entries) if sep and k in allowed}


def option(process, flag):
    argv=[os.fsdecode(x) for x in (process/'cmdline').read_bytes().split(b'\0') if x]
    return next((x.partition('=')[2] for x in argv if x.startswith(flag+'=')),None) or argv[argv.index(flag)+1]


def portal_owner():
    inodes={'socket:['+line.split()[6]+']' for line in Path('/proc/net/unix').read_text().splitlines()
            if line.endswith(' '+PORTAL_SOCKET)}
    matches=[]
    for process in Path('/proc').glob('[0-9]*'):
        try:
            if (process/'cwd').resolve()==ROOT and any(
                os.readlink(fd) in inodes for fd in (process/'fd').iterdir()
            ):
                matches.append(process)
        except OSError:
            continue
    [process]=matches
    return process


def candidate(source):
    head,needle,tail=source.partition('    def read_activity(')
    assert needle
    anchor="            if type(identity) is not dict or identity.get('tenant_id')!=g['tenant']:continue\n"
    assert tail.count(anchor)==1
    replacement="""            if type(identity) is not dict:continue
            if identity.get('tenant_id')!=g['tenant']:
                if op!='community_orders' or not attributed_orders or value.get('merchant_community_id')!=community['id']:
                    continue
                from scripts.community_merchant_affiliation import merchant_affiliation
                approval=merchant_affiliation(c,g['project'],identity)
                if approval is None or approval.get('community_id')!=community['id']:
                    continue
"""
    result=head+needle+tail.replace(anchor,replacement,1)
    compile(result,'community_reports.py','exec')
    return result


def replace(path,data,owner,group,mode):
    fd,name=tempfile.mkstemp(prefix='.f-report-scope-',dir=path.parent)
    try:
        with os.fdopen(fd,'wb') as stream:
            os.fchown(stream.fileno(),owner,group)
            os.fchmod(stream.fileno(),mode)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name,path)
    finally:
        Path(name).unlink(missing_ok=True)


def run():
    global stage
    stage=10
    portal=portal_owner()
    report=read_environment(portal,['COMMUNITY_F_REPORT_SOCKET'])['COMMUNITY_F_REPORT_SOCKET']
    assert Path(report).is_absolute() and Path(report).is_socket()
    pid=int(subprocess.check_output(['/usr/bin/systemctl','show','xuanjun-community-f-0130.service','-p','MainPID','--value'],timeout=4))
    assert pid>1
    names=['F_ONBOARDING_COMMUNITY_DIRECTORY','F_ONBOARDING_COMMUNITY_TENANT','F_ONBOARDING_COMMUNITY_PROJECT']
    settings=read_environment(Path('/proc')/str(pid),names)
    catalog_path=Path(settings[names[0]])
    info=catalog_path.stat()
    assert catalog_path.resolve()==catalog_path and stat.S_ISREG(info.st_mode) and info.st_uid==0
    assert not info.st_mode&0o022 and 0<info.st_size<=262144
    catalog=json.loads(catalog_path.read_bytes())
    assert catalog['version']==1 and catalog['tenant']==settings[names[1]] and catalog['project']==settings[names[2]]
    [community]=[item['id'] for item in catalog['records'] if item['name']=='社区1']
    assert re.fullmatch('co_[a-f0-9]{32}',community)
    plan=json.loads(Path(option(portal,'--plan')).read_bytes())
    grant=plan['community_admin_authority']['workspace_bindings']['/community/directory#platform_community_finance']
    assert grant['tenant']==catalog['tenant'] and grant['project']==catalog['project'] and grant['role']=='PLATFORM_OWNER'
    assert {'community_orders','community_earnings'}<=set(grant['operations'])
    python=Path(os.fsdecode((portal/'cmdline').read_bytes().split(b'\0',1)[0]))
    assert python.is_absolute() and python.resolve()==(portal/'exe').resolve()
    probe="""
import json,sys
sys.path.insert(0,sys.argv[1])
from scripts.community_f_report_client import read_f_activity
tenant,project,community=sys.argv[2:]
params=dict(community_id=community,after_id='',period={'mode':'month','year':2026,'month':12})
result=[]
for op in ('community_orders','community_earnings'):
    body=read_f_activity({'tenant':tenant,'project':project},{'id':community},op,params)
    assert isinstance(body.get('records'),list)
    result.append(len(body['records']))
print(json.dumps(result))
"""
    def check():
        result=subprocess.run(['/usr/bin/setpriv','--reuid',str(portal.stat().st_uid),'--regid',str(portal.stat().st_gid),
            '--clear-groups',str(python),'-IB','-c',probe,str(ROOT),grant['tenant'],grant['project'],community],
            cwd=ROOT,env={**os.environ,'COMMUNITY_F_REPORT_SOCKET':report},capture_output=True,timeout=20)
        return json.loads(result.stdout) if result.returncode==0 else None

    stage=11
    sockets=subprocess.check_output(['/usr/bin/systemctl','list-sockets','--all','--no-legend','--no-pager'],text=True,timeout=5)
    [entry]=[line.split() for line in sockets.splitlines() if line.split()[:1]==[report]]
    assert re.fullmatch('[a-zA-Z0-9_.@-]+[.]socket',entry[1])
    stage=111
    unit=entry[1][:-7]+'@.service'
    lines=subprocess.check_output(['/usr/bin/systemctl','cat',unit,'--no-pager'],text=True,timeout=5).splitlines()
    [command]=[line.partition('=')[2] for line in lines if line.startswith('ExecStart=') and line.partition('=')[2]]
    args=shlex.split(command)
    assert len(args)>=2 and Path(args[0]).is_absolute()
    [loader]=[Path(arg) for arg in args if arg.endswith('/serve.py')]
    stage=112
    assert loader.resolve()==loader and stat.S_ISREG(loader.stat().st_mode) and not loader.stat().st_mode&0o022
    discover="""
import importlib.util,runpy,sys
def resolve(module,*args,**kwargs):
    assert module=='scripts.serve_f_community_report'
    print(importlib.util.find_spec(module).origin)
    print(importlib.util.find_spec('scripts.community_reports').origin)
    return {}
runpy.run_module=resolve
runpy.run_path(sys.argv[1],run_name='__main__')
"""
    result=subprocess.run([args[0],'-IB','-c',discover,str(loader)],cwd=loader.parent,capture_output=True,timeout=5)
    stage=113
    assert result.returncode==0
    receiver,source=map(Path,result.stdout.decode().splitlines())
    assert source.name=='community_reports.py' and receiver.name=='serve_f_community_report.py'
    stage=114
    assert source.parent==receiver.parent and source.resolve()==source and source.is_file()
    assert source.is_relative_to('/var/lib') or source.is_relative_to('/home/admin')
    stage=115
    assert re.search(r'attributed_orders\s*=\s*True',receiver.read_text())
    original=source.read_bytes()
    stage=116
    proposed=candidate(original.decode()).encode()
    metadata=source.stat()
    assert stat.S_ISREG(metadata.st_mode) and not metadata.st_mode&0o022
    attrs=(metadata.st_uid,metadata.st_gid,stat.S_IMODE(metadata.st_mode))
    stage=12
    assert check()==[0,0]
    vault=ROOT.parent/'f-community-report-scope-rollbacks'
    vault.mkdir(mode=0o700,exist_ok=True)
    assert vault.resolve()==vault and vault.stat().st_uid==0 and stat.S_IMODE(vault.stat().st_mode)==0o700
    backup=Path(tempfile.mkdtemp(prefix='merchant-scope-',dir=vault))
    for name,data in (('before.py',original),('after.py',proposed)):
        with (backup/name).open('xb') as stream:
            os.fchmod(stream.fileno(),0o600)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
    assert (backup/'before.py').read_bytes()==original and source.read_bytes()==original
    stage=13
    try:
        replace(source,proposed,*attrs)
        assert source.read_bytes()==proposed
        assert check()==[1,0]
    except BaseException:
        if source.read_bytes()==proposed:
            replace(source,original,*attrs)
        assert source.read_bytes()==original and check()==[0,0]
        stage=14
        raise
    print('F_PORTAL_CONTROLLER_HELPER report_community_one_dec2026_orders_1',flush=True)
    print('F_PORTAL_CONTROLLER_HELPER report_community_one_dec2026_split_0',flush=True)
    print('F_PORTAL_CONTROLLER_HELPER report_verified_merchant_reader_'+hashlib.sha256(proposed).hexdigest()[:16],flush=True)


stage=1
if __name__=='__main__':
    try:
        run()
    except Exception:
        print('F_ASSEMBLY_PHASE HANDOFF RuntimeError',stage,flush=True)
        raise SystemExit(1) from None
