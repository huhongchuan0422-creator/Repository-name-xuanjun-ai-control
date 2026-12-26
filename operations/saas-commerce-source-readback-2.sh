#!/bin/bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import os,sys,stat,mmap,fcntl,hashlib,pwd,json,re
from pathlib import Path as P
ROOT=P('/usr/local/lib/xuanjun-customer-center')
ETC=P('/etc/xuanjun-customer-center')
KEY=b'"saas_provider_config"'
ENTERPRISE=b'"enterprise_case_provider_config"'
# Inspect structure only. Skip registration records, email, login, keys and all scalar contents.
TOKEN=re.compile(rb'"(?:[^"\\]|\\.)*"|[{},:\[\]]|[^\s"{}:,\[\]]+')
def shape(buf,registration=False):
    tokens=iter(TOKEN.finditer(buf))
    out={}
    def take():
        a=next(tokens)
        return a.start(),a.end()
    def keymatch(t,k):
        return t[1]-t[0]==len(k) and buf.find(k,t[0],t[1])==t[0]
    def scan(t,scope):
        c=buf[t[0]]
        if c==123:
            item=take()
            if buf[item[0]]==125:return
            while True:
                assert buf[item[0]]==34 and buf[take()[0]]==58
                value=take()
                child=None
                if scope=='config' and keymatch(item,b'"providers"'):child='providers'
                if scope=='config' and keymatch(item,b'"deployment_profile"'):
                    out['trial']=keymatch(value,b'"ACCOUNT_GEO_TRIAL_V1"')
                if scope=='providers':
                    for k,n in ((KEY,'saas'),(ENTERPRISE,'enterprise')):
                        if keymatch(item,k):
                            assert n not in out and buf[value[0]]==34 and value[1]-value[0]<=8192
                            out[n]=json.loads(buf[value[0]:value[1]])
                if scope=='registration':
                    for k,n in ((b'"customers"','customers'),(b'"operators"','operators')):
                        if keymatch(item,k):
                            assert n not in out and buf[value[0]]==91
                            out[n]=bool(re.compile(rb'\[\s*\{').match(buf,value[0]))
                scan(value,child)
                sep=buf[take()[0]]
                if sep==125:return
                assert sep==44
                item=take()
        elif c==91:
            item=take()
            if buf[item[0]]==93:return
            while True:
                scan(item,None)
                sep=buf[take()[0]]
                if sep==93:return
                assert sep==44
                item=take()
    scan(take(),'registration' if registration else 'config')
    assert next(tokens,None) is None
    return out
def inspect(p,uid,registration=False,metadata=False):
    assert p.is_absolute() and '..' not in p.parts and p.resolve(strict=True)==p
    if registration:
        st=p.parent.stat()
        assert st.st_uid==uid and not st.st_mode&0o077
    fd=os.open(p,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    try:
        st=os.fstat(fd)
        assert stat.S_ISREG(st.st_mode) and st.st_uid==uid and not st.st_mode&0o077 and st.st_nlink==1
        assert 0<st.st_size<=(65536 if registration else 4194304)
        if metadata:return True
        with mmap.mmap(fd,0,access=mmap.ACCESS_READ) as buf:
            result=shape(buf,registration)
        assert st.st_mtime_ns==os.fstat(fd).st_mtime_ns
        return result
    finally:os.close(fd)
def run():
    lock=open('/var/lib/xuanjun-pr122-site-hub/transaction.lock','rb')
    fcntl.flock(lock,fcntl.LOCK_SH|fcntl.LOCK_NB)
    mf=ROOT/'CUSTOMER_MANIFEST.json'
    assert mf.resolve()==mf
    data=json.loads(mf.read_bytes())['files']
    index={r['path']:r for r in data}
    assert len(index)==len(data)
    code={}
    for key in ('pr122_customer_profile','pr122_customer_ops','pr122_customer_http','saas_controlled_factory','registered_customer_projects','saas_registered_site','workspace'):
        k='scripts/'+key+'.py'
        p=ROOT/k
        assert p.resolve()==p and p.is_file()
        raw=p.read_bytes()
        assert hashlib.sha256(raw).hexdigest()==index[k]['sha256'] and len(raw)==index[k]['size']
        code[key]=raw
    admin,runtime=[inspect(ETC/n,0) for n in ('config.json','runtime.json')]
    http=code['pr122_customer_http']
    hook=all(k in http for k in (b'saas_provider_config',b'self.workspace_sources=attach(',b'sources=attach(center,sources)',b'view=view_projects('))
    hook=hook and b'RegisteredFactory(path,providers)' in code['saas_controlled_factory']
    hook=hook and b'Providers(config.get(' in code['pr122_customer_ops']
    profile=code['pr122_customer_profile']
    blocked=runtime.get('trial') and b"set(providers)=={'smtp'},'GEO_TRIAL_NO_MODEL'" in profile
    result=dict(manifest=True,trial=bool(runtime.get('trial')),smtpOnly=bool(blocked),sourceHook=hook)
    uid=pwd.getpwnam('xuanjun-customer').pw_uid
    for key in ('saas','enterprise'):
        value=runtime.get(key)
        valid=bool(value and value.startswith('/') and '..' not in P(value).parts)
        paired=bool(valid and admin.get(key)==value)
        result[key+'Admin']=bool(admin.get(key))
        result[key+'Runtime']=bool(value)
        result[key+'Pair']=paired
        exists=protected=False
        if paired:
            p=P(value)
            try:
                exists=p.is_file()
                proof=inspect(p,uid,True,key=='enterprise')
                protected=True
                if key=='saas':
                    for n in ('customers','operators'):
                        result[n]='present' if proof.get(n) else 'empty' if n in proof else 'missing'
            except Exception:pass
        result[key+'File']=exists
        result[key+'Protected']=protected
    result['factoryConfigured']=bool(hook and not blocked and result['saasPair'] and result['trial'])
    paired=int(result['saasPair'])+2*int(result['enterprisePair']); protected=int(result['saasProtected'])+2*int(result['enterpriseProtected'])
    # A structural probe cannot attest to a customer binding or an active process.
    return 140+paired+4*protected
try:status=run()
except BaseException:
    print('STRUCTURE_UNVERIFIED')
    status=90
sys.exit(status)
PY
