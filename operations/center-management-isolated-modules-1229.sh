#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
"""Isolated read-only contract check, no installation or service change."""
from pathlib import Path
import os,json,stat,hashlib,re,io,zipfile,fcntl,tempfile,subprocess,ast
pin='5c659e552c399a1d42c40aec6399de94b2ff5faa491d0727eb1e44e109186004'
payload='054b6274763aa6e1634b25d2cf05c936f6264cba970c7d3ede1f43b24041fe2f'
manifest='6465512bb77a32ee64922b0c8fa703cbf79191e825169961585cde3fea369fc5'
base=Path('/usr/local/lib/xuanjun-customer-center')
sha=lambda b:hashlib.sha256(b).hexdigest()
def read(path):
    if path.resolve(strict=True)!=path:raise ValueError()
    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as file:
        st=os.fstat(file.fileno())
        if not stat.S_ISREG(st.st_mode) or st.st_size>5000000:raise ValueError()
        return file.read(5000001)
def put(p,content):
    with p.open('xb') as stream:stream.write(content)
    p.chmod(0o444)
def check(directory):
    data=read(Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+payload+'.zip'))
    if sha(data)!=payload:return 131
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        if len(z.namelist())!=10 or len(set(z.namelist()))!=10:return 132
        if any(not re.fullmatch('[a-z0-9_]+[.]py',n) for n in z.namelist()):return 133
        if sum(x.file_size for x in z.infolist())>100000:return 134
        files={n:z.read(n) for n in z.namelist()}
    if sha(''.join(sha(b)+'  '+n+'\n' for n,b in sorted(files.items())).encode())!=manifest:return 135
    for name,content in files.items():put(directory/name,content)
    scripts=directory/'scripts'
    scripts.mkdir(mode=0o700)
    put(scripts/'__init__.py',b'')
    with open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb') as lock:
        fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
        raw=read(base/'CUSTOMER_MANIFEST.json')
        plan=json.loads(read(Path('/var/lib/xj-cloud-release-intake/center-account-8-1219')/('admin-'+pin)/'plan'))
        if plan['pin']!=pin or plan['after']['CUSTOMER_MANIFEST.json']!=sha(raw):return 136
        rows=json.loads(raw)['files']
        allow={x['path']:x['sha256'] for x in rows if re.fullmatch(r'scripts/(?:[A-Za-z_][A-Za-z_0-9]*[.]py|(?:catalog-origin|modules)[.]json)',x['path'])}
        def source(name):
            value=read(base/name)
            if sha(value)!=allow[name]:raise ValueError()
            put(directory/name,value)
            return value
        source('scripts/catalog-origin.json')
        source('scripts/modules.json')
        todo=[b.decode() for b in files.values()]
        visited=set()
        while todo:
            for node in ast.walk(ast.parse(todo.pop())):
                if isinstance(node,ast.ImportFrom):
                    names=[node.module] if node.module!='scripts' else ['scripts.'+a.name for a in node.names]
                elif isinstance(node,ast.Import):
                    names=[a.name for a in node.names]
                else:continue
                for n in names:
                    if not n or not n.startswith('scripts.'):continue
                    k=n.replace('.','/')+'.py'
                    if k not in allow or k in visited or k=='scripts/boot.py':continue
                    visited.add(k)
                    todo.append(source(k).decode('utf-8-sig'))
        if sha(read(base/'CUSTOMER_MANIFEST.json'))!=sha(raw):return 137
        put(directory/'allowed.json',json.dumps({k:allow[k] for k in visited}).encode())
    scripts.chmod(0o555)
    directory.chmod(0o555)
    args=['systemd-run','--wait','--collect','--quiet','--pipe']
    for rule in ('DynamicUser=yes','PrivateNetwork=yes','PrivateTmp=yes','ProtectHome=yes','NoNewPrivileges=yes',
            'PrivateDevices=yes','ProtectSystem=strict','UMask=0077','RuntimeMaxSec=65','TasksMax=32','MemoryMax=256M',
            'InaccessiblePaths=-/srv -/var/lib -/etc/xuanjun -/usr/local/lib/xuanjun-customer-center',
            'BindReadOnlyPaths='+str(directory)+':/run/customer-contract-qa/releases/isolated/fixture'):
        args+=['-p',rule]
    args+=['/usr/local/lib/xuanjun-customer-runtime/venv/bin/python','-IB','/run/customer-contract-qa/releases/isolated/fixture/run_fixture.py']
    p=subprocess.run(args,capture_output=True,timeout=80)
    logs=(p.stdout+b'\n'+p.stderr).decode('utf-8','replace')
    import pwd
    dest=Path('/srv/xj-shanghai-publish/cloud-exports')
    assert dest.resolve(strict=True)==dest and dest.stat().st_uid==0 and not dest.stat().st_mode&0o022
    frames=[(Path(path).name,int(n)) for path,n in re.findall(r'File "([a-zA-Z0-9._/-]+[.]py)", line ([0-9]+)',logs)]
    errors=re.findall(r'(?m)^(?:[a-zA-Z0-9_.]+\.)?(\w+Error):',logs)
    missing=re.findall(r"FileNotFoundError: \[Errno 2\][^\n]*?'([a-zA-Z0-9_./-]+)'",logs)
    evidence=dict(frames=frames[-10:],error=errors[-2:],missing=[Path(x).name[:72] for x in missing if Path(x).suffix in ('.py','.json','.css','.js','.html','.txt')][:3],tests=logs.count('... ok'),code=p.returncode)
    meta=dest/('isolated-module-'+payload[:22]+'.json')
    with meta.open('xb') as f:
        os.fchown(f.fileno(),0,pwd.getpwuid(988).pw_gid)
        os.fchmod(f.fileno(),0o640)
        f.write(json.dumps(evidence).encode())
    if p.returncode==0 and re.search('Ran 11 tests',logs) and 'OK' in logs and logs.count('... ok')==11:return 0
    if p.returncode==203:return 217
    if 'No module named' in logs:return 151 if 'cryptography' in logs else 152
    if 'AssertionError' in logs:return 153
    if 'PermissionError' in logs:return 154
    if 'FileNotFoundError' in logs:return 155
    if 'Traceback' in logs:
        kinds=['IndexError','TypeError','AttributeError','ImportError','RuntimeError','ValueError','LookupError','KeyError','SyntaxError','OperationalError','OSError','IntegrityError','Denied','Conflict','Unavailable','TimeoutError']
        for i,kind in enumerate(kinds):
            if 'enterContext' in logs:return 216
            if re.search(r'(?m)^(?:[a-zA-Z0-9_.]+\.)?'+kind+r'[:\n]',logs):return 181+i
        return 156
    if 'FAILED' in logs:return 157
    return 158
try:
    with tempfile.TemporaryDirectory(dir='/run') as tmp:
        folder=Path(tmp)/'case'
        folder.mkdir()
        code=check(folder)
except BlockingIOError:code=161
except Exception:code=162
raise SystemExit(code)
PY
