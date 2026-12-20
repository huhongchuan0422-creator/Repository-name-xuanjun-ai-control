#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sqlite3,time,os,json,re,subprocess,hashlib,datetime,pwd
root=Path('/var/lib/xuanjun-customer-center/center.sqlite')
assert root.resolve()==root and root.is_file()
now=int(time.time())
start=now-86400
out={'at':now}
def query():
    uid=pwd.getpwnam('xuanjun-customer')
    assert uid.pw_uid==986 and root.stat().st_uid==986
    os.setgroups([]);os.setgid(uid.pw_gid);os.setuid(986)
    db=sqlite3.connect(root.as_uri()+'?mode=ro',uri=True,timeout=4)
    db.execute('PRAGMA query_only=ON')
    db.execute('BEGIN')
    def one(q,args=()):return db.execute(q,args).fetchone()[0]
    def read(k):
        r=db.execute('SELECT v FROM settings WHERE k=?',(k,)).fetchone()
        return json.loads(r[0]) if r else {}
    m=read('shop_manager_v1')
    u=m.get('user_id')
    f=read('ecosystem_founder_v1')
    out['manager']=int(bool(u) and m==dict(version=1,user_id=u,active=True,permissions=['catalog.price','gifts.manage']) and m['active'] is True and type(m['version']) is int and one('select count(*) from accounts where id=? and verified=1',(u,))==1)
    out['sameFounder']=int(bool(u) and f==dict(version=1,user_id=u,active=True) and f['active'] is True and type(f['version']) is int)
    valid=' from sessions s join accounts a on a.id=s.user_id where a.verified=1 and a.epoch=s.epoch and s.expires>?'
    out['sessions']=one('select count(*) from sessions')
    out['active']=one('select count(*)'+valid,(now,))
    out['owners']=one('select count(distinct s.user_id)'+valid,(now,))
    out['managerSessions']=one('select count(*)'+valid+' and s.user_id=?',(now,u))
    out['unknownOwner']=one('select count(*) from sessions s left join accounts a on a.id=s.user_id where a.id is null')
    for name,event in [('grants','TOOL_GIFT_GRANT'),('revokes','TOOL_GIFT_REVOKE')]:
        out[name],out[name+'Other']=db.execute('select count(*),count(case when actor<>? then 1 end) from audit where event=? and at between ? and ?',(u,event,start,now)).fetchone()
    out['unmatchedGrants']=one("select count(*) from web23_tool_grants g where not exists(select 1 from audit a where a.event='TOOL_GIFT_GRANT' and a.object_id=g.id)")
    out.update(prices=0,pricesOther=0,migrations=0,unknownEvent=0,badDigest=0)
    for actor,event,body,digest in db.execute("select actor,event,body,digest from shop_price_history"):
        if hashlib.sha256(body).hexdigest()!=digest:out['badDigest']+=1
        stamp=datetime.datetime.fromisoformat(json.loads(body)['generatedAt'].replace('Z','+00:00')).timestamp()
        if not start<=stamp<=now:continue
        op=json.loads(event).get('action')
        if op in ('price','visibility','restore'):
            out['prices']+=1
            if actor!=u:out['pricesOther']+=1
        elif op in ('apply_modules','rollback_modules','catalog_scope','restore_scope') and actor=='product-scope-1220':out['migrations']+=1
        else:out['unknownEvent']+=1
    db.rollback();db.close()
    return out
r,w=os.pipe()
child=os.fork()
if not child:
    os.close(r)
    try:os.write(w,json.dumps(query()).encode())
    except Exception:os._exit(7)
    os._exit(0)
os.close(w)
assert os.waitpid(child,0)[1]==0
out=json.loads(os.read(r,4096))
os.close(r)
url='https://xuanjunai.xin/customer/center/management/api/management'
res=subprocess.run(['curl','-s','--max-time','7','--noproxy','*','--resolve','xuanjunai.xin:443:127.0.0.1','-H','X-XJ-Management: 1','-H','Sec-Fetch-Site: same-origin','-H','Sec-Fetch-Mode: same-origin','-H','Sec-Fetch-Dest: empty','-o','/dev/null','-w','%{http_code}',url],capture_output=True)
out['anonymous']=int(res.stdout) if res.returncode==0 else 0
out.update(logFiles=0,logged=0,rejected=0,successful=0)
for p in Path('/var/log/nginx').glob('*access*.log*'):
    if not p.is_file() or p.is_symlink() or p.stat().st_mtime<start or p.suffix=='.gz':continue
    with p.open('rb') as file:
        out['logFiles']+=1
        for line in file:
            if b'/customer/center/management/api/management' not in line:continue
            match=re.search(rb'\[([^]]+)\] "(?:GET|POST|HEAD) /customer/center/management/api/management HTTP/[0-9.]+" (\d{3}) ',line)
            if not match:continue
            try:stamp=datetime.datetime.strptime(match[1].decode(),'%d/%b/%Y:%H:%M:%S %z').timestamp()
            except ValueError:continue
            if not start<=stamp<=now:continue
            out['logged']+=1
            out['rejected']+=int(match[2] in (b'401',b'403'))
            out['successful']+=int(match[2].startswith(b'2'))
fd=os.open('/tmp/pr122-locale21-shop-admin-audit-1220a.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
    f.write(json.dumps(out)+'\n');os.fchmod(f.fileno(),0o644)
PY
