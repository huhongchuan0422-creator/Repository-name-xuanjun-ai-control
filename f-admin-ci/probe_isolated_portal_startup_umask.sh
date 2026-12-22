#!/usr/bin/bash
set -euo pipefail
/usr/bin/python3.11 -IB - <<'PY'
import json,os,re,stat,subprocess,sys,time
from pathlib import Path
sys.excepthook=lambda t,e,b:print('F_ASSEMBLY_PHASE HANDOFF AssertionError',b.tb_lineno,flush=True)
live=Path('/run/xuanjun-community-preview/preview.sock')
targets={'socket:['+line.split()[6]+']' for line in Path('/proc/net/unix').read_text().splitlines() if line.endswith(' '+str(live))}
owners=[]
for candidate in Path('/proc').glob('[0-9]*'):
    try:
        if any(os.readlink(f) in targets for f in (candidate/'fd').iterdir()):owners.append(candidate)
    except OSError:pass
[portal]=owners
assert portal.stat().st_uid>0
source=Path('/var/lib/xuanjun-community-preview/native-test-20261121/app-aliyun-relay-20261121')
assert (portal/'cwd').resolve()==source
argv=(portal/'cmdline').read_bytes().split(b'\0')[:-1]
assert any(x in (b'scripts.community_platform_host',) or x.endswith(b'/scripts/community_platform_host.py') for x in argv)
roots=[r for r in Path('/var/lib').glob('f-admin-parallel-runtime-*') if (r/'portal/application-isolated.json').is_file()]
assert len(roots)==1 and roots[0].stat().st_uid==0 and not roots[0].stat().st_mode&0o022
root=roots[0]; slot=root/'portal'
plan=json.loads((slot/'host.json').read_bytes())
assert plan['center_root']==str(slot/'center') and plan['runtime_directory']==str(slot/'runtime')
socket=slot/'replay.sock'
assert socket!=live
if socket.exists():
    assert socket.is_socket() and not socket.is_symlink() and str(socket) not in Path('/proc/net/unix').read_text()
    socket.unlink()
target=slot/'config/replay.json'
plan['socket_path']=str(socket)
app=slot/'config/replay-app.json'
assert not app.is_symlink()
app.write_bytes((slot/'application-isolated.json').read_bytes())
os.chown(app,*portal.stat()[4:6])
app.chmod(0o600)
plan['application_config']=str(app)
target.write_text(json.dumps(plan))
os.chown(target,portal.stat().st_uid,portal.stat().st_gid)
target.chmod(0o600)
decoded=[os.fsdecode(v) for v in argv]
def argument(key):
    for index,value in enumerate(decoded):
        if value==key:return decoded[index+1]
        if value.startswith(key+'='):return value.split('=',1)[1]
    return None
store=argument('--applicant-ocr-store-reference')
if store:
    import sqlite3
    reference=Path(store)
    if reference.parent==Path('/proc/self/fd'):
        descriptor=portal/'fd'/reference.name
        reference=Path(os.readlink(descriptor)).resolve(strict=True)
        assert os.path.samefile(descriptor,reference)
    assert reference.is_absolute() and reference.is_file() and not reference.is_symlink()
    assert reference.stat().st_uid==portal.stat().st_uid and reference.stat().st_mode&0o077==0
    ocr=slot/'replay-ocr'
    ocr.mkdir(mode=0o700,exist_ok=True)
    os.chown(ocr,portal.stat().st_uid,portal.stat().st_gid)
    clone=ocr/'jobs.sqlite'
    assert not clone.is_symlink()
    with sqlite3.connect(reference.as_uri()+'?mode=ro',uri=True,timeout=2) as db:
        with sqlite3.connect(clone,timeout=2) as out:
            db.backup(out)
            assert out.execute('PRAGMA quick_check').fetchone()==('ok',)
    os.chown(clone,portal.stat().st_uid,portal.stat().st_gid)
    clone.chmod(0o600)
command=slot/'replay-launch.py'
assert not command.is_symlink()
command.write_text('''
import fcntl,os,re,resource,sys,stat
from pathlib import Path
proc=Path('/proc')/sys.argv[1]
uid,gid=proc.stat()[4:6]
argv=(proc/'cmdline').read_bytes().split(b'\\0')[:-1]
env=dict(x.split(b'=',1) for x in (proc/'environ').read_bytes().split(b'\\0') if b'=' in x)
cwd=(proc/'cwd').resolve()
fds={}
named={
    b'--applicant-aliyun-ocr-relay-caller-fd': (uid,0o400),
    b'--applicant-aliyun-direct-sign-fd': (0,0o600),
}
named_inodes=set()
requested={}
def attach(fd,policy=None):
    ref=proc/'fd'/str(fd)
    meta=ref.stat()
    assert stat.S_ISREG(meta.st_mode) and meta.st_nlink==1
    if policy is None:
        assert meta.st_uid==uid and not meta.st_mode&0o077
    else:
        owner,mode=policy
        assert meta.st_uid==owner and stat.S_IMODE(meta.st_mode)==mode
        path=Path(os.readlink(ref))
        assert path.is_absolute() and path.resolve(strict=True)==path and os.path.samefile(path,ref)
        identity=(meta.st_dev,meta.st_ino)
        assert identity not in named_inodes
        named_inodes.add(identity)
    info=(proc/'fdinfo'/str(fd)).read_text()
    flags=int(re.search(r"(?m)^flags:\\s+([0-7]+)",info)[1],8)
    assert flags&os.O_ACCMODE==os.O_RDONLY and not flags&getattr(os,'O_PATH',0)
    if fd in fds:
        return
    original=os.open(ref,os.O_RDONLY|os.O_CLOEXEC)
    try:
        checked=os.fstat(original)
        assert (meta.st_dev,meta.st_ino)==(checked.st_dev,checked.st_ino)
        fds[fd]=fcntl.fcntl(original,fcntl.F_DUPFD_CLOEXEC,temporary_floor)
    finally:
        os.close(original)
for i,arg in enumerate(list(argv)):
    flag=arg.partition(b'=')[0]
    if flag!=b'--plan' and flag not in named and not re.fullmatch(rb'--(?:applicant-)?ocr-[a-z-]+',flag):continue
    inline=b'=' in arg
    at=i if inline else i+1
    value=arg.partition(b'=')[2] if inline else argv[at]
    if flag in named:
        assert value.isdigit() and int(value)>=3
        number=int(value)
        assert number not in requested
        requested[number]=named[flag]
        continue
    if flag==b'--applicant-ocr-store-reference' and len(sys.argv)>3 and sys.argv[3]:
        argv[at]=(flag+b'=' if inline else b'')+os.fsencode(sys.argv[3])
        continue
    if flag==b'--plan':
        argv[at]=(flag+b'=' if inline else b'')+os.fsencode(sys.argv[2])
        continue
    match=re.fullmatch(rb'(?:/proc/self/fd/|fd:/*)?([0-9]{1,3})',value)
    if match and int(match[1])<3:continue
    if match:
        fd=int(match[1])
        requested.setdefault(fd,None)
for key,value in env.items():
    if b'OCR' in key and key.endswith(b'_FD') and value.isdigit() and int(value)>=3:
        requested.setdefault(int(value),None)
temporary_floor=max(requested,default=2)+1
limit=resource.getrlimit(resource.RLIMIT_NOFILE)[0]
assert limit==resource.RLIM_INFINITY or temporary_floor+len(requested)<=limit
for fd,policy in requested.items():
    attach(fd,policy)
for fd,source in fds.items():
    if fd!=source:os.dup2(source,fd)
    os.set_inheritable(fd,True)
os.chdir(cwd)
status=(proc/'status').read_text()
groups=[int(value) for value in re.search(r'(?m)^Groups:[ \t]*(.*)$',status)[1].split()]
os.umask(0o077)
os.setgroups(groups);os.setgid(gid);os.setuid(uid)
os.execve(argv[0],argv,env)
''')
command.chmod(0o400)
unit=f'xj-f-portal-recovery-test-{os.getpid()}.service'
run=subprocess.Popen(['/usr/bin/systemd-run','--quiet','--wait','--pipe','--unit',unit,
    '-p','PrivateNetwork=yes','-p','ProtectSystem=strict','-p','RestrictAddressFamilies=AF_UNIX',
    '-p','RuntimeMaxSec=60','-p','NoNewPrivileges=yes','-p',f'ReadWritePaths={slot}',
    '/usr/bin/python3.11','-IB',str(command),portal.name,str(target),str(clone) if store else ''],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
try:
    until=time.monotonic()+12
    while not socket.exists() and run.poll() is None and time.monotonic()<until:time.sleep(.2)
    if not socket.is_socket() and run.poll() is not None:
        out,err=run.communicate(timeout=2)
        lines=re.findall(rb'line ([0-9]{1,4}), in',err)
        result=int((lines or [600+int(bool(out))*2+int(bool(err))])[-1])
        print('F_ASSEMBLY_PHASE COMPILE RuntimeError',result,flush=True)
    assert socket.is_socket()
    from urllib.parse import urlsplit
    status=subprocess.check_output(['/usr/bin/setpriv','--reuid',str(plan['nginx_uid']),'--regid',str(plan['nginx_gid']),
        '--clear-groups','/usr/bin/curl','-fsS','--max-time','4','--unix-socket',str(socket),'-H',
        'Host: '+urlsplit(plan['https_origin']).netloc,'-H','X-Xuanjun-Client-IP: 127.0.0.1',
        'http://localhost/community/health'],timeout=6)
    assert status
    import hashlib
    controller=source.parent/'workbench-auto-20261123.l5XPGaCJ/controller'
    preflight=controller/'preflight.py'
    assert hashlib.sha256(preflight.read_bytes()).hexdigest()=='17d8751cd340e63146fb10ff6bb724e60cd8c93d768ae25de822206e4152457b'
    sys.path.insert(0,str(controller))
    from preflight import identity_from_status
    pid=int(subprocess.check_output(['/usr/bin/systemctl','show',unit,'-p','MainPID','--value'],timeout=4))
    assert pid>1
    listener=Path('/proc')/str(pid)
    assert listener!=portal and listener.stat().st_uid==portal.stat().st_uid
    identity={line.split()[6] for line in (listener/'net/unix').read_text().splitlines()
              if line.endswith(' '+str(socket))}
    assert len(identity)==1
    inodes={'socket:['+inode+']' for inode in identity}
    assert any(fd.readlink().as_posix() in inodes for fd in (listener/'fd').iterdir())
    def attributes(process):
        return dict(line.split(':',1) for line in (process/'status').read_text().splitlines() if ':' in line)
    old,new=attributes(portal),attributes(listener)
    for name in ('Uid','Gid','Groups','Umask','NoNewPrivs'):
        print('F_PORTAL_CONTROLLER_HELPER isolated_authority_'+name.lower()+'_'+
              ('same' if old[name].split()==new[name].split() else 'different'),flush=True)
    assert all(old[name].split()==new[name].split() for name in ('Uid','Gid','Groups'))
    assert new['Umask'].strip()=='0077' and new['NoNewPrivs'].strip()=='1'
    try:
        identity_from_status((listener/'status').read_text())
    except Exception:
        # This isolated unit requires NoNewPrivileges even when the original unit did not.
        # The production launcher still requires its original full identity check.
        if old['NoNewPrivs'].strip()!='0':
            raise
        print('F_PORTAL_CONTROLLER_HELPER isolated_authority_test_requires_stronger_nnp',flush=True)
    else:
        print('F_PORTAL_CONTROLLER_HELPER isolated_authority_exact_original_match',flush=True)
    assert set(item.partition(b'=')[0] for item in (listener/'environ').read_bytes().split(b'\0') if item)==set(
        item.partition(b'=')[0] for item in (portal/'environ').read_bytes().split(b'\0') if item)
    print('F_PORTAL_CONTROLLER_HELPER isolated_portal_mask_groups_runtime_keys_verified',flush=True)
finally:
    subprocess.run(['/usr/bin/systemctl','stop',unit],check=False,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=6)
PY
