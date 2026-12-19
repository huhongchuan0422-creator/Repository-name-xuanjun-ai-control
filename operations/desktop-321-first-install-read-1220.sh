#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
from pathlib import Path as P
import hashlib,json,os,pwd,subprocess
def sha(b):return hashlib.sha256(b).hexdigest()
import grp,sqlite3
name='xuanjun-desktop'
base=P('/opt')/name
etc=P('/etc')/name
vault=P('/var/backups')/name
state=P('/var/lib')/name
rid='993c94edb38f10c96b79c4c8ee11fd7c0a70d76d252ab57e7b2fd385459928fa'
route=P('/etc/nginx/snippets/xuanjun-desktop.conf')
db=state/'workspace.sqlite'
d=dict(runtime=(base/'venv/bin/gunicorn').is_file(),py311=P('/usr/bin/python3.11').is_file(),service=False,
 registry=(etc/'config.json').exists(),readyConfig=(etc/(rid+'.json')).exists(),release=(base/'releases'/rid).is_dir(),
 hasApplication=db.is_file(),link=(base/'current').is_symlink(),active=(vault/'current.json').is_file(),
 pending=(vault/'switching.json').exists(),snippet=route.is_file(),
 reserved=route.is_file() and route.read_bytes()==b'# Reserved for xuanjun-desktop; inactive.\n')
try:
 u=pwd.getpwnam(name)
 d['service']=u.pw_uid!=0 and u.pw_gid==grp.getgrnam(name).gr_gid and u.pw_shell.endswith(('/nologin','/false'))
except KeyError:pass
d['units']=sum((P('/etc/systemd/system')/(name+x)).is_file() for x in ('.socket','.service','-tick.service','-tick.timer'))
d['private_configs']=sum(1 for p in etc.glob('*.json') if p.is_file() and not p.is_symlink()) if etc.is_dir() else 0
nginx=subprocess.run(['nginx','-T'],stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=8)
d['nginx_ok']=nginx.returncode==0
d['active_include']=b'# configuration file '+bytes(route)+b':' in nginx.stdout
d['existing_workspace_prefix']=b'location ^~ /customer/workspace/ {' in nginx.stdout
d['geo_separate']=b'location = /customer/workspace/geo/' in nginx.stdout
d['intake']=(P('/srv/xj-shanghai-publish/registered-incoming')/'ops-576a33b22d9c980d4308bfa650fa39770e4abad6a98e29817f42a28bc801b002.zip').is_file()
d['center']=subprocess.call(['systemctl','is-active','--quiet','xuanjun-customer-center.service'])==0
fd=os.open('/tmp/xj-sh-capacity-cloudready321-1219.json',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
with os.fdopen(fd,'w') as f:
 json.dump(d,f);f.flush();os.fchown(fd,0,pwd.getpwuid(988).pw_gid);os.fchmod(fd,0o640)
PY