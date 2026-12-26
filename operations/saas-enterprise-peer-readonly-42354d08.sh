#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,pwd,grp,socket,struct,subprocess,json,re,stat,shlex,hashlib,glob
from pathlib import Path as P
R={}
def stop(n):
    print(json.dumps(R,sort_keys=True,separators=(',',':')))
    raise SystemExit(n)
def ok(k,v,n):
    R[k]=bool(v)
    if not v:stop(n)
def unit(name):
    out=subprocess.run(['/usr/bin/systemctl','show',name+'.service','--property=ActiveState,MainPID,User,WorkingDirectory'],
      stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=6,encoding='utf8')
    return dict(x.split('=',1) for x in out.stdout.splitlines() if '=' in x)
def parse(data):
    words=shlex.shlex(data,posix=True,punctuation_chars='{};')
    words.whitespace_split=True
    stack=[[]]; row=[]
    for t in words:
        if any(c not in '{};' for c in t):
            row.append(t)
            continue
        for sep in t:
            if sep=='{':
                body=[]
                stack[-1].append((row,body));stack.append(body)
            elif sep=='}':stack.pop()
            elif row:stack[-1].append((row,None))
            row=[]
    if len(stack)!=1 or row:raise ValueError
    return stack[0]
ROOT=P('/etc/nginx')
SITE=ROOT/'conf.d/pr122-xuanjunai-https.conf'
URL='/customer/center/api/enterprise'
def nodes(path,seen=()):
    p=path.resolve()
    if p in seen or len(seen)>8:return []
    if ROOT not in p.parents or not p.is_file() or p.stat().st_size>2097152:return []
    if p.suffix not in ('.inc','.conf'):return []
    if re.search('secret|password|key|credential|auth_basic|token|private|ssl|certificate',str(p),re.I):return []
    def expand(tree):
        for args,body in tree:
            if len(args)==2 and args[0]=='include':
                target=ROOT/args[1]
                if ROOT not in target.parents or '..' in target.parts:continue
                if target.suffix not in ('.inc','.conf'):continue
                for f in sorted(glob.glob(str(target)))[:48]:
                    fp=P(f)
                    if not re.search('xuanjun|pr122|center|customer|enterprise|route|location|proxy|shared',fp.name,re.I):continue
                    R['include_seen']=True
                    yield from nodes(fp,seen+(p,))
            elif body is None:yield args,None
            else:yield args,list(expand(body))
    return list(expand(parse(p.read_text(errors='replace'))))
def locs(rows):
    for a,b in rows:
        if a[:1]==['location'] and b is not None:
            if a[1:]==['=',URL]:yield b
            yield from locs(b)
def targets(rows):
    for a,b in rows:
        if a[:1]==['proxy_pass'] and len(a)==2:yield a[1]
        if a[:1]==['if'] and b is not None:
            R['nested_if']=True
            yield from targets(b)
def route():
    vhosts=[]
    for args,body in nodes(SITE):
        if args!=['server'] or not body:continue
        if not any(a[:1]==['server_name'] and 'xuanjunai.xin' in a[1:] for a,b in body):continue
        if any(a[:1]==['listen'] and len(a)>1 and re.search('(^|:)443$',a[1]) for a,b in body):vhosts.append(body)
    ok('https_vhost',len(vhosts)==1,76)
    parts=list(locs(vhosts[0]))
    ok('enterprise_exact',parts,77)
    ok('unique_location',len(parts)==1,78)
    upstream=set(targets(parts[0]))
    ok('unique_proxy',len(upstream)==1,79)
    m=re.fullmatch(r'http://unix:(/run/[-a-zA-Z0-9_./]+\.sock)(?::(.*))?',upstream.pop())
    ok('unix_proxy',m,80)
    R['uri_suffix']=bool(m[2])
    ok('uri_preserved',m[2] in (None,'',URL,'$request_uri','$uri',URL+'$is_args$args','$uri$is_args$args'),81)
    return m[1]
def run():
    ok('nginx_active',unit('nginx').get('ActiveState')=='active',75)
    path=route()
    paths={'shared':'/run/xuanjun-customer-api/enterprise.sock','dedicated':'/run/xuanjun-enterprise-api/http.sock','center':'/run/xuanjun-customer-api/http.sock'}
    for label,dest in paths.items():R['configured_'+label]=path==dest
    ok('project_socket',path in paths.values(),82)
    name='xuanjun-enterprise-api' if R['configured_dedicated'] else 'xuanjun-customer-center'
    base=P('/usr/local/lib')/name
    info=unit(name)
    ok('unit_active',info.get('ActiveState')=='active' and int(info.get('MainPID') or 0)>1,83)
    pid=int(info['MainPID'])
    user=pwd.getpwnam('xuanjun-customer')
    ok('unit_user',info.get('User') in (user.pw_name,str(user.pw_uid)),84)
    ok('unit_project',info.get('WorkingDirectory')==str(base),85)
    p=P(path)
    ok('unix_socket',p.resolve()==p and p.is_socket(),86)
    st=p.stat()
    ok('socket_scope',st.st_uid==user.pw_uid and st.st_gid==grp.getgrnam('nginx').gr_gid and stat.S_IMODE(st.st_mode)==0o660,87)
    # Existing QA peer check. Connect only to the exact project socket; never send or receive application bytes.
    try:
        with socket.socket(socket.AF_UNIX,socket.SOCK_STREAM) as sock:
            sock.settimeout(3)
            sock.connect(path)
            owner,uid,gid=struct.unpack('3i',sock.getsockopt(socket.SOL_SOCKET,socket.SO_PEERCRED,12))
    except OSError:stop(88)
    ok('same_service_pid',owner==pid,89)
    ok('same_service_user',uid==st.st_uid,90)
    ok('stable_socket',os.path.samestat(st,p.stat()) and unit(name).get('MainPID')==str(pid),91)
    mf=base/'CUSTOMER_MANIFEST.json'
    ok('manifest',mf.resolve()==mf and mf.is_file(),92)
    rows={x['path']:x for x in json.loads(mf.read_bytes())['files']}
    def code(n):
        key='scripts/'+n+'.py'
        f=base/key
        if key not in rows or f.resolve()!=f or not f.is_file():return b''
        b=f.read_bytes()
        return b if rows[key]['sha256']==hashlib.sha256(b).hexdigest() and rows[key]['size']==len(b) else b''
    http=code('pr122_customer_http')
    listener=code('enterprise_listener')
    R['atomic_link']=b'os.link(' in listener and b'.enterprise-' in listener
    R['shared_entry']=b'serve_with_enterprise' in http
    R['case_dispatch']=b'cases_route.dispatch(' in http
    R['preexisting_provider']=bool(code('enterprise_case_provider'))
    R['finance_matches']=hashlib.sha256(code('community_saas_finance_authority')).hexdigest()=='1b5a07369cc4cfd50796e54dc64414a5684afd6ac4c4a0decf96112e8c90bfb1'
    if R['configured_dedicated']:stop(73)
    if R['configured_center']:stop(74)
    ok('shared_handler',R['shared_entry'] and listener and R['case_dispatch'],93)
    ok('shared_modules',all(code(n) for n in ('enterprise_services','enterprise_accounts','case_market','cases_route')),94)
    stop(0)
try:run()
except Exception:stop(95)
PY
