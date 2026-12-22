#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjcalc.XXXXXXXX)
cat > "$d/job" <<'PY'
import os,glob,collections,hashlib,stat,time
from pathlib import Path
os.chdir('/var/www/wenwenwenyiyiyi.work')
dirs=sorted(Path('releases').glob('pr122-*'),key=lambda p:p.stat().st_mtime,reverse=True)[3:]
idx=[set() for _ in range(4)]
v=[0]*4
for base in dirs:
 p=base/'public'
 if not p.is_dir(): continue
 print(base,os.path.realpath(p))
 for f in p.rglob('*'):
  st=f.lstat()
  if not stat.S_ISREG(st.st_mode) or st.st_uid or st.st_nlink!=1 or st.st_mode&0o022:continue
  k=hashlib.sha256(f.read_bytes()).digest()
  for i,x in enumerate([(k,st.st_mtime_ns),(k,int(st.st_mtime)),k,(k,f.suffix)]):
   if x in idx[i]:v[i]+=st.st_blocks*512
   idx[i].add(x)
print('savings',v)
PY
cat > "$d/start" <<'EOF'
cd "$(dirname "$0")"
python3 -I job >out 2>&1
install -m 600 -o xj-shanghai-publish out /run/xj-disk-sizes-1222
rm -f job out start
rmdir "$PWD"
EOF
systemd-run --quiet --collect -p RuntimeMaxSec=600 -p Nice=12 /usr/bin/bash "$d/start"