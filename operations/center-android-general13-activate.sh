#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path
import sys,os,hashlib,zipfile,io,subprocess,json,re,tempfile,fcntl,time
action='activate'
digest='133efff57061e3809312cd91cc6646dc59874f9e9489cd323108089e194b85fe'
src=Path('/srv/xj-shanghai-publish/registered-incoming')/('ops-'+digest+'.zip')
def check(v,n):
 if not v:sys.exit(n)
check(src.resolve()==src and src.is_file(),30)
b=src.read_bytes()
check(hashlib.sha256(b).hexdigest()==digest,31)
z=zipfile.ZipFile(io.BytesIO(b))
items={}
for app,code in [('com.xuanjun.customer.review',13)]:
 a=app+'/'+str(code)+'.apk'
 m=app+'/latest.json'
 data=z.read(a)
 check(json.loads(z.read(m))==dict(package=app,versionCode=code,bytes=len(data),sha256=hashlib.sha256(data).hexdigest()),32)
 items[a]=data
 items[m]=z.read(m)
check(sorted(items)==sorted(z.namelist()),33)
d=Path('/var/lib/xj-cloud-release-intake/mobile-'+digest[:16])
check(d.resolve()==d,34)
d.mkdir(exist_ok=True,mode=0o700)
lock=open(d/'lock','a')
fcntl.flock(lock,fcntl.LOCK_EX)
target=Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
check(target.resolve()==target and target.is_file(),35)
base=Path('/var/www/xj-mobile-'+digest[:16])
check(base.resolve()==base,36)
before=d/'vhost.before'
after=d/'vhost.after'
prefix='/downloads/updates/android/'
old_dir=Path('/var/www/xj-mobile-75fb1f6095a75096')
old_feed=(old_dir/m).read_bytes()
check(json.loads(old_feed)==dict(package=app,versionCode=12,bytes=1454731,sha256='8c00409284054a256201eeed9ea7239d764f6426d2abd1120cc45e75a32a60ad'),56)
def validate(active):
 global fail
 for k,v in items.items():
  result=subprocess.run(['curl','--noproxy','*','--max-time','25','--resolve','xuanjunai.xin:443:127.0.0.1','-sS','-w','%{http_code}','https://xuanjunai.xin'+prefix+k],capture_output=True)
  if result.returncode or (result.stdout!=v+b'200' if active else (not result.stdout.endswith(b'404') if k==a else not result.stdout.endswith(b'200') or result.stdout[:-3]!=old_feed)):
   fail=60+list(items).index(k)*10+{b'403':1,b'404':2,b'200':3,b'301':4,b'302':5,b'500':6,b'503':7,b'400':8}.get(result.stdout[-3:],9)
   return False
 return True
def swap(a,b):
 check(target.read_bytes()==a.read_bytes(),48)
 old=target.stat()
 fd,tmp=tempfile.mkstemp(dir=target.parent)
 with os.fdopen(fd,'wb') as f:
  f.write(b.read_bytes());f.flush();os.fchown(fd,old.st_uid,old.st_gid);os.fchmod(fd,old.st_mode&0o777);os.fsync(fd)
 os.replace(tmp,target)
def reload():
 subprocess.run(['/usr/sbin/nginx','-t'],check=True)
 subprocess.run(['systemctl','reload','nginx'],check=True)
 time.sleep(2)
if action=='prepare':
 check(validate(False),37)
 text=target.read_text()
 old='    location = '+prefix+m+' { limit_except GET { deny all; } alias '+str(old_dir/m)+'; types { } default_type application/json; expires -1; }'
 check(text.count(old)==1 and prefix+a not in text,51)
 new=old.replace(str(old_dir/m),str(base/m))+'\n    location = '+prefix+a+' { limit_except GET { deny all; } alias '+str(base/a)+'; types { } default_type application/vnd.android.package-archive; expires -1; }'
 main=Path('/etc/nginx/nginx.conf').read_text()
 pat=r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$'
 check(len(re.findall(pat,main))==1,39)
 check(not before.exists() and not after.exists(),40)
 before.write_bytes(target.read_bytes())
 after.write_text(text.replace(old,new,1))
 inc='\n'.join('    include '+str(after if f==target else f)+';' for f in sorted(target.parent.glob('*.conf')))
 (d/'test.conf').write_text(re.sub(pat,lambda _:inc,main))
 check(subprocess.run(['/usr/sbin/nginx','-t','-c',str(d/'test.conf')]).returncode==0,41)
 check(not base.exists(),42)
 base.mkdir();base.chmod(0o755)
 for k,v in items.items():
  f=base/k
  f.parent.mkdir(exist_ok=True);f.parent.chmod(0o755)
  with f.open('xb') as out:out.write(v)
  f.chmod(0o644)
 (d/'ready').write_text(hashlib.sha256(before.read_bytes()+after.read_bytes()).hexdigest())
else:
 check((d/'ready').read_text()==hashlib.sha256(before.read_bytes()+after.read_bytes()).hexdigest(),44)
 if action=='rollback':
  swap(after,before);reload();check(validate(False),45)
 else:
  check(all((base/k).resolve()==base/k and (base/k).read_bytes()==v for k,v in items.items()),46)
  if action=='activate':
   check(validate(False),47)
   swap(before,after)
   try:
    reload()
    for retry in range(5):
     if validate(True):break
     time.sleep(2)
    else:sys.exit(fail)
   except BaseException:
    swap(after,before);reload();raise
  else:check(target.read_bytes()==after.read_bytes() and validate(True),50)
PY