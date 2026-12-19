#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import os,hashlib,stat,secrets,json,subprocess,time,http.client,re,tempfile
from pathlib import Path
ref='PR122-INDEXNOW-PUBLIC-V1'
vault=Path('/var/lib/xj-cloud-release-intake')/ref
conf=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
sha=lambda b:hashlib.sha256(b).hexdigest()
expected='fbfba9862c0d3bbea6e5a93b19e41b81ffbd70160847401470f2b6004f172351'
host='xuanjunai.xin'
def save(p,b):
    fd=os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    with os.fdopen(fd,'wb') as f:f.write(b);f.flush();os.fsync(f.fileno())
def request(path):
    c=http.client.HTTPSConnection(host,timeout=6)
    try:
        c.request('GET',path,headers={'Cache-Control':'no-cache'})
        r=c.getresponse()
        return r.status,r.getheader('Content-Type',''),r.read(3000000)
    finally:c.close()
def note(result):
    status=dict(stage='checked',state=result,current=sha(conf.read_bytes()),status={'text_verified':result=='verified','notified':False,'withdraw_ready':result=='verified'})
    p=Path('/tmp/pr122-locale21-a9fbe0d1422f-ownership.jsonl')
    save(p,(json.dumps(status)+'\n').encode())
    p.chmod(0o644)
def run(cmd):
    subprocess.run(cmd,check=True,capture_output=True,timeout=10)
def reload():
    run(['/usr/sbin/nginx','-t'])
    run(['/usr/bin/systemctl','reload','nginx'])
    time.sleep(2)
def switch(old,new):
    assert conf.resolve()==conf and conf.read_bytes()==old
    st=conf.stat();assert st.st_uid==0 and stat.S_ISREG(st.st_mode)
    fd,tmp=tempfile.mkstemp(dir=conf.parent,prefix='.pr122-ownership-')
    try:
        with os.fdopen(fd,'wb') as f:
            os.fchmod(fd,stat.S_IMODE(st.st_mode));os.fchown(fd,st.st_uid,st.st_gid)
            f.write(new);f.flush();os.fsync(fd)
        assert conf.read_bytes()==old
        os.replace(tmp,conf)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)
before=conf.read_bytes()
anchor=b'    root $xj_locale21_root;'
assert sha(before)==expected and before.count(anchor)==1
assert vault.resolve()==vault and not vault.exists()
b=Path('/var/www/wenwenwenyiyiyi.work')
roots=[(b/'current').resolve()/'public']+list((b/'public-deltas').glob('pr122-locale21-*'))
for d in roots:
    if d.resolve()!=d or not d.is_dir():continue
    for f in d.glob('*.txt'):
        if re.fullmatch('[A-Za-z0-9-]{8,128}',f.stem) and not f.is_symlink() and f.is_file() and f.stat().st_size<513:
            assert f.read_bytes().strip()!=f.stem.encode()
assert not re.search(rb'indexnow|location\s*=\s*/[A-Za-z0-9-]{8,128}\.txt',before,re.I)
checks=['/','/robots.txt','/sitemap.xml','/customer/center/api/me']
orig=[request(x) for x in checks]
assert [x[0] for x in orig]==[200,200,200,403]
vault.mkdir(mode=0o700)
token=secrets.token_hex(16)
uri='/'+token+'.txt'
assert all(not os.path.lexists(d/uri[1:]) for d in roots)
assert token.encode() not in before
save(vault/'key',token.encode())
inc=vault/'mapping.inc'
snippet=('location = '+uri+' { access_log off; error_log /dev/null crit; if ($host != xuanjunai.xin) { return 404; } if ($request_method !~ ^(GET|HEAD)$) { return 405; } default_type text/plain; charset utf-8; add_header X-Content-Type-Options nosniff always; add_header Cache-Control "no-store" always; return 200 "'+token+'"; }\n')
save(inc,snippet.encode())
line=('    include '+str(inc)+';\n').encode()
after=before.replace(anchor,line+anchor,1)
save(vault/'before',before);save(vault/'after',after)
testconf=vault/'test.conf'
main=Path('/etc/nginx/nginx.conf').read_text()
pattern=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
assert len(re.findall(pattern,main))==1
includes='\n'.join('    include '+str(vault/'after' if f==conf else f)+';' for f in sorted(conf.parent.glob('*.conf')))
save(testconf,re.sub(pattern,lambda _:includes,main).encode())
run(['/usr/sbin/nginx','-t','-c',str(testconf)])
try:
    switch(before,after)
    reload()
    code,ctype,data=request(uri)
    assert code==200 and ctype.startswith('text/plain') and data==token.encode()
    assert [request(x) for x in checks]==orig
    save(vault/'verified',sha(after).encode())
    note('verified')
except BaseException:
    if conf.read_bytes()==after:
        switch(after,before);reload()
    note('rolled_back')
    raise
PY
