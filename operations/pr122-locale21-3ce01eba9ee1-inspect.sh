#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -B - <<'PY'
import re,os,json,hashlib,time,shutil
from pathlib import Path
n='pr122-locale21-3ce01eba9ee1'
p=Path('/var/lib/xj-cloud-release-intake')/n
s=(p/'after2').read_text()
a={'freeMiB':shutil.disk_usage(p).free//1048576}
for u in ['/ar/','/zh-cn/','/en/','/fr/','/']:
 a[u]=[line.strip()[:190] for line in s.splitlines() if line.strip().startswith(('location = '+u+' ',u+' '))][:3]
a['workers']=0;a['recentWorkers']=0
for f in Path('/proc').glob('[0-9]*/cmdline'):
 try:
    if f.read_bytes().startswith(b'nginx: worker'):
        a['workers']+=1;a['recentWorkers']+=int(time.time()-f.parent.stat().st_ctime<240)
 except OSError:pass
f=Path('/var/log/nginx/error.log')
if f.is_file() and not f.is_symlink():
 with f.open('rb') as x:
    x.seek(max(0,f.stat().st_size-2000000));lines=[l for l in x if b'2026/12/19 23:24' in l or b'2026/12/19 15:24' in l]
    a['errors']={k:sum(k.encode() in l for l in lines) for k in ['emerg','critical','alert','memory','failed','too many','worker','reconfiguring','signal','cannot allocate','duplicate','map_hash']}
fd=os.open('/tmp/'+n+'-inspect.jsonl',os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o644)
os.fchmod(fd,0o644)
with os.fdopen(fd,'w') as o:o.write(json.dumps(dict(stage='checked',state='routes',current=hashlib.sha256(s.encode()).hexdigest(),status=a))+'\n')
PY
