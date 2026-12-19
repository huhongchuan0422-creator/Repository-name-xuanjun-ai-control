#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,shutil,json,stat,subprocess,pathlib,time,pwd,re
P=pathlib.Path
out={}
def free():return shutil.disk_usage('/var').free//1048576
out['before']=free()
def du(path,depth=1):
 try:r=subprocess.run(['du','-x','-B1M','-d',str(depth),'--',str(path)],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=7)
 except subprocess.TimeoutExpired:return {}
 return {v:int(n) for line in r.stdout.decode(errors='replace').splitlines() if '\t' in line for n,v in [line.split('\t',1)] if n.isdecimal() and int(n)>=10}
# No task names or filenames. Return category totals only.
def safe(p):return p.is_dir() and not p.is_symlink() and p.resolve()==p
def report(path,allowed):
 d=du(path)
 out[str(path)]={P(p).name if p!=str(path) else 'total':n for p,n in d.items() if p==str(path) or P(p).name in allowed}
 out[str(path)]['otherTop']=sorted([n for p,n in d.items() if p!=str(path) and P(p).name not in allowed],reverse=True)[:4]
for path in ['/var','/var/lib','/opt','/home','/root','/var/cache','/var/www','/tmp','/usr']:
 if safe(P(path)):
  report(path,'lib www backups apt dnf yum docker containerd snapd systemd journal cache log tmp local share bin .cache .npm .openclaw openclaw .local xj-cloud-release-intake verified nginx pip npm python3 node_modules github-runner actions-runner _work .cargo .rustup .nvm .gradle .config wenwenwenyiyiyi.work'.split())
homes=[P('/root')]+[p for p in P('/home').iterdir() if safe(p)]
claws=[p/'.openclaw' for p in homes]+[P('/var/lib/openclaw'),P('/opt/openclaw')]
for idx,p in enumerate(claws):
 if not safe(p):continue
 d=du(p,2);groups={}
 for k,n in d.items():
  a=P(k).relative_to(p).parts
  if not a:groups['total']=n;continue
  key='workspace' if a[0].startswith('workspace') else (a[0] if a[0] in 'agents browser credentials media skills extensions plugins logs backups memory sessions cache .cache downloads node_modules .git tmp dist build canvas devices runtime'.split() else 'other')
  if len(a)==2:
   if key not in ('workspace','browser','agents'):continue
   key+='/'+(a[1] if a[1] in '.git .cache .pytest_cache node_modules .venv dist build tmp cache backups outputs logs memory sessions artifacts downloads target .npm user-data'.split() else 'other')
  groups[key]=groups.get(key,0)+n
 out['oc'+str(idx)]=groups
if os.path.exists('/usr/bin/apt-get'):
 try:out['aptClean']=subprocess.run(['/usr/bin/apt-get','clean'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=8).returncode
 except subprocess.TimeoutExpired:out['aptClean']='timeout'
out['after']=free()
fd=os.open('/tmp/xj-sh-capacity-d1-1219.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(out,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY
