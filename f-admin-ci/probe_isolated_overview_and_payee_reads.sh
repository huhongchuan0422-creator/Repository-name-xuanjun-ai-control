#!/usr/bin/bash
set -euo pipefail
pid=$(systemctl show -p MainPID --value xuanjun-community-f-0130.service)
/usr/bin/python3.11 -IB - "$pid" <<'PY'
import hashlib,json,os,re,subprocess,sys,time
from pathlib import Path
sys.excepthook=lambda t,e,b:print('F_ASSEMBLY_PHASE HANDOFF AssertionError',b.tb_lineno)
proc=Path('/proc')/sys.argv[1]
uid,gid=proc.stat()[4:6]
assert uid>0
argv=[os.fsdecode(v) for v in (proc/'cmdline').read_bytes().split(b'\0') if v]
proc_env=dict(p.split(b'=',1) for p in (proc/'environ').read_bytes().split(b'\0') if b'=' in p)
def option(name):
    return next((value.split('=',1)[1] for value in argv if value.startswith(name+'=')),None) or argv[argv.index(name)+1]
settings=json.loads(Path(os.fsdecode(proc_env[b'F_MALL_SETTINGS_CONFIG'])).read_bytes())
roots=[p for p in Path('/var/lib').glob('f-admin-parallel-runtime-*') if (p/'native/receiver-isolated.json').is_file()]
assert len(roots)==1
root=roots[0]
native=root/'native'
assert root.stat().st_uid==0 and not root.stat().st_mode&0o022
native.chmod(0o755)
work=native/'overview-payee-smoke'
work.mkdir(mode=0o700,exist_ok=True)
assert work.resolve()==work
os.chown(work,uid,gid)
work.chmod(0o700)
plan=json.loads((native/'receiver-isolated.json').read_bytes())
pair=json.loads((root/'f-mall-read-realms.json').read_bytes())
assert plan['center_root']==str(native/'center') and plan['runtime_directory']==str(native/'runtime')
for directory in (native/'center',native/'runtime',native/'center/objects'):
    directory.mkdir(mode=0o700,exist_ok=True)
    os.chown(directory,uid,gid)
    directory.chmod(0o700)
lock=native/'runtime/runtime.lock'
lock.touch(mode=0o600,exist_ok=True)
for entry in [lock,*native.glob('runtime/*.sqlite'),native/'center/center.sqlite']:
    assert entry.is_file() and not entry.is_symlink()
    entry.chmod(0o600)
    os.chown(entry,uid,gid)
known='version center_root runtime_directory application_config principals bindings operations reviewers socket_path https_origin nginx_uid nginx_gid community_admin_authority registration_scenes community_grants'.split()
plan={key:plan[key] for key in known if key in plan}
references=[]
for name,path in [('keys',option('--center-keys')),('secret',option('--wechat-secret')),
                  ('application_config',plan['application_config'])]:
    path=Path(path).resolve(strict=True)
    assert path.is_file() and not path.stat().st_mode&0o077
    target=work/(name+'.json')
    target.touch(mode=0o600,exist_ok=True)
    os.chown(target,uid,gid)
    if name=='application_config':
        target.write_bytes(path.read_bytes())
    else:
        references.extend(['-p',f'BindReadOnlyPaths={path}:{target}'])
    if name in plan:plan[name]=str(target)
def file(name,data):
    path=work/name
    path.write_text(data,encoding='utf-8')
    path.chmod(0o600)
    os.chown(path,uid,gid)
    return path
shadow=file('plan.json',json.dumps(plan))
from urllib.request import urlopen
source=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
name='community_mall_settings_bridge.py'
native_live=Path('/home/admin/f-0130-test-slot/mall-preflight-NTuLpI')/name
portal_live=source/'scripts'/name
assert all(path.resolve()==path for path in (native_live,portal_live))
prefix=('https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/')
def checked(revision,name,digest):
    with urlopen(prefix+revision+'/f-admin-ci/'+name,timeout=6) as response:
        data=response.read(65537)
    assert len(data)<=65536 and hashlib.sha256(data).hexdigest()==digest
    return data
def transform(revision,name,digest):
    result={}
    exec(compile(checked(revision,name,digest),name,'exec'),result)
    return result
overview_ref='95c1fd21c4d0ea538afc8ebe792d19898fb7cd79'
overview=transform(overview_ref,'upgrade_platform_overview.py',
                   '1fefb2b413246b379db301dfe68a867bab019ef08c72272eef66b3b61c53dd61')
candidate=checked(overview_ref,'f_mall_read_bridge_candidate.py',
                  '6e26a1f899e9bd9f1d76f750ff4a37d2869ba6f24c6d18b18fe1129a739d2787')
payee=transform('265e3ead3f82474a0a35b25330aba17101902b04','upgrade_payee_reads.py',
                '33f483eed44ad86b1670963772043323d136f608f9c0a6ee1d883fc1b1255072')
module=file('public-reader.py',payee['upgrade'](overview['upgrade_receiver'](native_live.read_text(),candidate.decode())))
sender=file('portal-sender.py',payee['upgrade_sender'](overview['upgrade_sender'](portal_live.read_text())))
payee['upgrade_dispatch'](overview['upgrade_portal_dispatch']((source/'scripts/community_admin_management.py').read_text()))
receiver=work/'reader.sock'
if receiver.exists():
    assert receiver.is_socket() and not receiver.is_symlink() and str(receiver) not in Path('/proc/net/unix').read_text()
    receiver.unlink()
runner=file('receiver.py', '''
import os,runpy,sys
from pathlib import Path
p=Path(sys.argv[1])
sys.path.insert(0,sys.argv[2])
try:
    import scripts
    scripts.__path__=[str(p.parent/'policy'),*scripts.__path__]
    from scripts.community_platform_host import PlatformHost
    api=runpy.run_path(str(p/'public-reader.py'))
    with PlatformHost.open(str(p/'plan.json'),str(p/'keys.json'),str(p/'secret.json')) as host:
        from types import SimpleNamespace
        app=host.application
        mall=app.identity.scenes['f-love-mall']
        def allowed(project,scope):
            return (project==mall['project'] and scope==app.identity.runtime.bindings[mall['principal']]
                    and scope['store_id']==scope['merchant_id']=='platform-love-mall')
        app.commerce.is_platform_mall=allowed
        def settings_probe(grant,operation,params):
            assert operation in ('mall_payee_options','mall_payee_read')
            assert grant['role']=='PLATFORM_OWNER' and allowed(grant['project'],grant['scope'])
            return {'fixture_operation':operation}
        resolve=SimpleNamespace(application=app,settings_scene='f-love-mall',settings=settings_probe)
        import socket
        with socket.socket(socket.AF_UNIX) as listener:
            listener.bind(str(p/'reader.sock'))
            os.chown(p/'reader.sock',os.geteuid(),int(sys.argv[4]))
            os.chmod(p/'reader.sock',0o660)
            listener.listen(1)
            for index in range(8):
                client,_=listener.accept()
                with client:
                    api['serve_mall_settings'](client,portal_uid=int(sys.argv[3]),resolve_grant=lambda _:None,binding=resolve,scene=resolve.settings_scene)
except Exception as e:
    import zlib
    (p/'failure').write_text(type(e).__name__+' '+str(zlib.crc32(str(e).encode())%10000))
    raise
''')
failure=work/'failure'
failure.unlink(missing_ok=True)
unit=f'xj-f-reader-ci-{os.getpid()}.service'
portal_socket='/run/xuanjun-community-preview/preview.sock'
portal_inodes={'socket:['+line.split()[6]+']' for line in Path('/proc/net/unix').read_text().splitlines() if line.endswith(' '+portal_socket)}
portals=[]
for process in Path('/proc').glob('[0-9]*'):
    try:
        if process.stat().st_uid==settings['portal_uid'] and any(os.readlink(fd) in portal_inodes for fd in (process/'fd').iterdir()):
            portals.append(process)
    except OSError:
        pass
assert len(portals)==1
interpreter=Path(os.fsdecode((portals[0]/'cmdline').read_bytes().split(b'\0')[0]))
command=['/usr/bin/systemd-run','--quiet','--wait','--pipe','--unit',unit,'-p','PrivateNetwork=yes',
         '-p','RestrictAddressFamilies=AF_UNIX','-p','ProtectSystem=strict','-p','NoNewPrivileges=yes',
         '-p','RuntimeMaxSec=90','-p',f'ReadWritePaths={native}',
         '--setenv=F_MALL_READ_REALMS='+json.dumps(pair,separators=(',',':')),*references,
         '/usr/bin/setpriv','--reuid',str(uid),'--regid',str(gid),'--clear-groups',str(interpreter),'-IB',str(runner),str(work),
         str(source),str(settings['portal_uid']),str(settings['portal_gid'])]
worker=subprocess.Popen(command,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
try:
    deadline=time.monotonic()+15
    while not receiver.exists() and worker.poll() is None and time.monotonic()<deadline:
        time.sleep(.2)
    if not receiver.exists():
        msg=failure.read_text() if failure.is_file() else 'RuntimeError 2'
        if re.fullmatch(r'[A-Za-z]+ [0-9]{1,4}',msg):print('F_ASSEMBLY_PHASE COMPILE',msg,flush=True)
        raise RuntimeError()
    os.chown(work,uid,settings['portal_gid'])
    work.chmod(0o750)
    client=file('probe.py', """
import json
import runpy
import sys
send=runpy.run_path(sys.argv[1])['send_mall_settings']
wire=send.__globals__
original_send=wire['_send']
def observed_send(connection,body,limit):
    print('F_PORTAL_CONTROLLER_HELPER payee_client_sends_portal_'+str(int('portal' in body)),flush=True)
    return original_send(connection,body,limit)
wire['_send']=observed_send
project,tenant=json.loads(sys.argv[3])
actor=dict(uid='fixture-isolated-f-reader',kind='ROOT',project=project,tenant=tenant,revision=1)
def read(operation,params,identity=actor):
    return send(sys.argv[2],identity,operation,params,scene='f-love-mall')
overview=read('mall_overview',{})
orders=read('mall_orders',{'after_id':0,'status':'ALL'})
merchants=read('mall_merchants',{'after_workspace':''})
customers=read('mall_customers',{'after_id':''})
assert orders['records'] and merchants['records'] and customers['records']
assert overview['project_user_count']>=len(customers['records'])
assert sum(overview['order_counts'].values())>=len(orders['records'])
assert overview['signed_net_payment_minor']==overview['signed_gross_payment_minor']-overview['signed_refund_minor']
for operation,params in (('mall_payee_options',{}),('mall_payee_read',{'scene':'f-love-mall'})):
    result=read(operation,params)
    assert result=={'fixture_operation':operation}
    try:
        read(operation,params,dict(actor,tenant='outside-fixture'))
    except PermissionError:
        pass
    else:
        raise AssertionError('FOREIGN_REALM_ACCEPTED')
""")
    for path in (client,sender):
        os.chown(path,uid,settings['portal_gid'])
        path.chmod(0o640)
    result=subprocess.run(['/usr/bin/setpriv','--reuid',str(settings['portal_uid']),'--regid',str(settings['portal_gid']),
                           '--clear-groups','/usr/bin/python3.11','-IB',str(client),str(sender),str(receiver),
                           json.dumps(pair['portal'])],timeout=15,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    for line in result.stdout.splitlines():
        if re.fullmatch(rb'F_PORTAL_CONTROLLER_HELPER payee_client_sends_portal_[01]',line):
            print(line.decode(),flush=True)
    if result.returncode:
        lines=re.findall(rb'File "[^"\n]+/probe\.py", line ([0-9]{1,3})',result.stderr)
        if lines:
            print('F_ASSEMBLY_PHASE COMPILE RuntimeError',200+int(lines[-1]),flush=True)
        cause=re.findall(rb'(?m)^(PermissionError|ValueError|TimeoutError|ConnectionRefusedError|AssertionError)(?=[:\n])',result.stderr)
        if cause:
            print('F_ASSEMBLY_PHASE COMPILE',cause[-1].decode(),201,flush=True)
        for tag,code in ((b'INVALID_PLATFORM_MALL_SETTINGS_REQUEST', 301),
                         (b'PLATFORM_MALL_SETTINGS_UNAVAILABLE', 302),
                         (b'PLATFORM_MALL_SETTINGS_DENIED', 303)):
            if tag in result.stderr:
                print('F_ASSEMBLY_PHASE COMPILE RuntimeError',code,flush=True)
        failure_path=work/'overview-error'
        if failure_path.is_file() or failure.is_file():
            reason=(failure_path if failure_path.is_file() else failure).read_text()
            if re.fullmatch(r'[A-Za-z]+ [0-9]{1,4}',reason):
                print('F_ASSEMBLY_PHASE COMPILE',reason,flush=True)
        raise RuntimeError('ISOLATED_OVERVIEW_CLIENT_FAILED')
    print('F_PORTAL_CONTROLLER_HELPER overview_lists_payee_scope_and_foreign_denial_passed',flush=True)
finally:
    subprocess.run(['/usr/bin/systemctl','stop',unit],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=6)
PY
