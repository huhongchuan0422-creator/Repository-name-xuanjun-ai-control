#!/bin/bash
# Launch a single time-bounded isolated preflight. The cloud transport
# returns before the download finishes. A second action checks the receipt.
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import hashlib, os, subprocess, sys
from pathlib import Path

probe = r"""
from pathlib import Path
from hashlib import sha256
from tempfile import TemporaryDirectory
from subprocess import run,DEVNULL,PIPE,TimeoutExpired
import json,os,stat,shutil

supervisor = 'b171cb8a682884fa94d3afe3e831272cebd2433d6ad6d89dc3df8d7ac1cde2ce'
pin = '5e71d014a798f154f0bf569f7b3b580b6506ddc3981fadbe8c7947c9bb8ea008'
release = 'rust-v0.180.0'
binary = 'codex-x86_64-unknown-linux-musl'
url = 'https://github.com/openai/codex/releases/download/'+release+'/'+binary+'.tar.gz'
path = Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+supervisor+'.zip')
if path.resolve(strict=True)!=path or not path.is_file() or path.stat().st_size>1024*1024:
    raise SystemExit(61)
source = path.read_bytes()
if sha256(source).hexdigest()!=supervisor:
    raise SystemExit(62)
if shutil.disk_usage('/var/lib').free < 2300*1024*1024:
    raise SystemExit(63)

probe = '''
from pathlib import Path
from hashlib import sha256
import os,sys,json,socket,subprocess
if os.geteuid()==0:raise SystemExit(71)
try:
    socket.socket(socket.AF_INET,socket.SOCK_STREAM)
except OSError:
    pass
else:
    raise SystemExit(72)
credentials=Path(os.environ['CREDENTIALS_DIRECTORY'])
source=credentials/'supervisor.zip'
if sha256(source.read_bytes()).hexdigest()!=sys.argv[1]:raise SystemExit(73)
sys.path.insert(0,str(source))
import vendor_linux_native as native
import shanghai_subscription_supervisor
runtime=Path(sys.argv[2])
record=dict(executable=sys.argv[3],release=sys.argv[4],sha256=sys.argv[5])
config=dict(credentials_directory=credentials,runtime_directory=runtime,
            executable_root=Path(sys.argv[3]).parent,approved=record)
native.preflight(**config)
version=subprocess.run([sys.argv[3],'--version'],capture_output=True,timeout=4,
                       env={'HOME':str(runtime),'CODEX_HOME':str(runtime),'PATH':'/usr/bin:/bin'})
if version.returncode or version.stdout.strip()!=b'codex-cli 0.180.0':raise SystemExit(84)
native.check_empty_host(**config)
if any(runtime.iterdir()):raise SystemExit(74)
print('CLEAN_EMPTY_HOST')
'''

with TemporaryDirectory(prefix='xj-native-',dir='/var/lib') as temp:
    work = Path(temp)
    package = work/'official.tar.gz'
    response = run(['/usr/bin/curl','-q','--fail','--silent','--location','--max-time','125',
                    '--retry','1','--retry-max-time','210','--connect-timeout','15',
                    '--proto','=https','--proto-redir','=https','--max-filesize','127284127',
                    '--output',str(package),url],stdout=DEVNULL,stderr=DEVNULL)
    if response.returncode:raise SystemExit(100+min(99,response.returncode))
    if package.stat().st_size!=127284127 or sha256(package.read_bytes()).hexdigest()!=pin:
        raise SystemExit(65)
    exe=work/'codex'
    with exe.open('xb') as out:
        result=run(['/usr/bin/tar','-xOzf',str(package),'--',binary],stdout=out,stderr=DEVNULL)
    if result.returncode or exe.stat().st_size<1024: raise SystemExit(66)
    package.unlink()
    with exe.open('rb') as f:
        digest=sha256()
        for chunk in iter(lambda:f.read(1048576),b''):digest.update(chunk)
    (work/'supervisor.zip').write_bytes(source)
    (work/'check.py').write_text(probe)
    (work/'codex-subscription-native.json').write_text(json.dumps(dict(
        release=release,executable=str(exe),sha256=digest.hexdigest())))
    exe.chmod(0o755)
    work.chmod(0o711)
    unit=work.name
    runtime=Path('/run')/unit
    args=['/usr/bin/systemd-run','--quiet','--wait','--pipe','--collect','--unit='+unit]
    for prop in ['DynamicUser=yes','NoNewPrivileges=yes','PrivateNetwork=yes','PrivateTmp=yes',
                 'PrivateDevices=yes','ProtectSystem=strict','ProtectHome=yes','KillMode=control-group',
                 'RestrictAddressFamilies=AF_UNIX','RuntimeMaxSec=32','TimeoutStopSec=2',
                 'RuntimeDirectory='+unit,'RuntimeDirectoryMode=0700']:
        args.extend(['--property',prop])
    for name in ['supervisor.zip','check.py','codex-subscription-native.json']:
        args.extend(['--property','LoadCredential='+name+':'+str(work/name)])
    args.extend(['/bin/sh','-c','exec /usr/bin/python3 -IB "$CREDENTIALS_DIRECTORY/check.py" "$@"',
                 'check',supervisor,str(runtime),str(exe),release,digest.hexdigest()])
    try:
        result=run(args,stdout=PIPE,stderr=PIPE,timeout=37)
    except TimeoutExpired:
        run(['/usr/bin/systemctl','stop',unit],stdout=DEVNULL,stderr=DEVNULL,timeout=3)
        raise SystemExit(67)
    if result.returncode in (71,72,73,74,84):raise SystemExit(result.returncode)
    if result.returncode:
        for n,label in enumerate((b'UNTRUSTED_CODEX_PATH',b'UNTRUSTED_CODEX_DIRECTORY',
                 b'CODEX_DIRECTORY_NOT_PRIVATE',b'UNTRUSTED_CODEX_FILE',b'CODEX_REGISTRATION_NOT_PRIVATE',
                 b'CODEX_RUNTIME_OWNER_REQUIRED',b'CODEX_REGISTRATION_DOES_NOT_MATCH_APPROVED_RELEASE',
                 b'CODEX_EXECUTABLE_DIGEST_CHANGED',b'PermissionError',b'ModuleNotFoundError',
                 b'FileNotFoundError',b'Auth service closed',b'TimeoutError',b'RuntimeError',
                 b'AttributeError',b'TypeError',b'ValueError',b'ImportError',b'Traceback',
                 b'Failed to',b'No such file',b'Unknown assignment',b'Permission denied'),150):
            if label in result.stderr:raise SystemExit(n)
        raise SystemExit(174 if result.returncode==1 else 175)
    if result.returncode or result.stdout.strip()!=b'CLEAN_EMPTY_HOST':raise SystemExit(68)
    if runtime.exists():raise SystemExit(69)
"""

stamp=hashlib.sha256(probe.encode()).hexdigest()
receipt=Path('/run/xj-probe-'+stamp)
if receipt.exists() or receipt.is_symlink():
    raise SystemExit(76)
runner = """
import os,sys
status=70
try:
    exec(compile(sys.argv[1],'isolated-native-check','exec'),{'__name__':'__main__'})
except SystemExit as outcome:
    status=int(outcome.code)
except Exception:
    status=75
else:
    status=0
fd=os.open(sys.argv[2],os.O_EXCL|os.O_WRONLY|os.O_CREAT|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as out:
    out.write(str(status))
raise SystemExit(status)
"""
command=['/usr/bin/systemd-run','--unit=xj-probe-'+stamp[:20],'--quiet','--collect',
         '--property=RuntimeMaxSec=325','--property=UMask=0077','--property=PrivateTmp=yes',
         '--property=ProtectHome=yes','--property=KillMode=control-group',
         '/usr/bin/python3','-IB','-c',runner,probe,str(receipt)]
if subprocess.run(command,timeout=8).returncode:
    sys.exit(77)
PY
