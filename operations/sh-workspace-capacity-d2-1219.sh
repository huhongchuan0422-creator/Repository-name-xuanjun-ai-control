#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import os,pwd,subprocess,json,shutil,time,stat,re,pathlib
P=pathlib.Path
def free():return shutil.disk_usage('/var').free//1048576
out={'before':free()}
def safe(p):return p.is_dir() and p.resolve()==p
def du(p):
 try:r=subprocess.run(['du','-x','-B1M','-d','1',str(p)],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=4)
 except subprocess.TimeoutExpired:return []
 return [(int(n),P(v)) for l in r.stdout.decode(errors='replace').splitlines() if '\t' in l for n,v in [l.split('\t',1)] if n.isdecimal() and int(n)>=8 and v!=str(p)]
def write():
 fd=os.open('/tmp/xj-sh-capacity-d2-1219.json',os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
 with os.fdopen(fd,'w') as f:
  json.dump(out,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
common='cache .cache workspace workspaces .npm npm _cacache .git .local node_modules build dist venv .venv pip uv ms-playwright playwright chromium playwright-python browser backups extensions plugins skills agents sessions workspace-main media tmp logs .openclaw models pnpm .pnpm-store releases public current public-deltas archives verified packages app .rustup .cargo tools go wheels http http-v2 downloads .gradle bin share runner _work npm-cache huggingface fontconfig storage'.split()
def category(name,root):
 if name in common:return name
 if root in ['/opt','/var/lib'] and re.fullmatch('[A-Za-z0-9_.-]{1,60}',name):return name
 for label in ['openclaw','workspace','pr122','xj-','aliyun','nginx','node-','systemd-private','runner','npm','docker','pip-','codex','python','pnpm','cache','mysql','snapshot','backup','release','temp','chrom','tar.gz']:
  if label in name.lower():return 'group-'+label
 return 'other'
def inspect(p,key):
 if not safe(p):return
 out[key]=[[category(k.name,str(p)),n,int((time.time()-k.stat().st_mtime)//86400)] for n,k in sorted(du(p),reverse=True)[:15] if k.exists()]
for s in ['/root/.cache','/root','/opt','/var/tmp','/tmp','/var/lib','/var/www/wenwenwenyiyiyi.work','/var/lib/xj-cloud-release-intake']:
 inspect(P(s),s)
claw=[]
for p in [P('/root/.openclaw'),P('/var/lib/openclaw'),P('/opt/openclaw')]+[x/'.openclaw' for x in P('/home').iterdir()]+[p for p in P('/opt').iterdir() if 'openclaw' in p.name.lower()]:
 if not safe(p) or p in claw:continue
 claw.append(p);idx=str(len(claw));inspect(p,'oc'+idx)
 for j,w in enumerate(p.glob('workspace*')):
  inspect(w,'oc'+idx+'-ws'+str(j))
 for n in ['.cache','.openclaw','cache','agents','browser']:
  inspect(p/n,'oc'+idx+'-'+n)
for p in P('/proc').glob('[0-9]*'):
 try:
  if 'openclaw' not in (p/'comm').read_text().lower():continue
  root=(p/'cwd').resolve()
  if root==P('/') or not safe(root):continue
  inspect(root,'oc-running-'+str(len(out)))
 except OSError:pass
if shutil.which('dnf'):
 try:out['dnf']=subprocess.run(['dnf','-q','clean','all'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=8).returncode
 except subprocess.TimeoutExpired:out['dnf']='timeout'
out['after']=free();write()
PY
