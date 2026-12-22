#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjcare.XXXXXXXX)
cat > "$d/job" <<'PY'
import os,hashlib,subprocess as sp,zipfile,json,glob
from pathlib import Path as P
for d in glob.glob('/var/backups/xj-cold-sh-*-1222'):
 p=P(d)
 if not (p/'sha256').exists():continue
 assert sp.call(['sha256sum','-c','sha256'],cwd=p,stdout=sp.DEVNULL)==0
 with zipfile.ZipFile(p/'copies.zip') as z:
  assert z.testzip() is None
  m=json.loads(z.read('manifest.json'))
  for k in z.namelist():
   if k!='manifest.json':assert hashlib.sha256(z.read(k)).hexdigest()==k
  print('ok',p.name,len(m))
os.system("systemctl is-active nginx; nginx -t 2>&1|tail -2; curl -sS --max-time 12 --resolve wenwenwenyiyiyi.work:443:127.0.0.1 -o /dev/null -w 'web %{http_code}\\n' https://wenwenwenyiyiyi.work/; df -B1 --output=avail /")
os.system("du -xm --max-depth=1 /home/githubrunner/.f17-intake-* /var/tmp /var/cache /home/githubrunner/actions-runner/_diag /home/admin/backup 2>/dev/null|sort -nr|head -14")
PY
cat > "$d/start" <<'EOF'
cd "$(dirname "$0")"
umask 077
python3 -I -u job >out 2>&1
echo "exit $? avail $(df -B1 --output=avail / |tail -1)" >>out
install -m 600 -o xj-shanghai-publish out /run/xj-disk-sizes-1222
rm -f job out start
rmdir "$PWD"
EOF
systemd-run --quiet --collect -p RuntimeMaxSec=1800 -p Nice=12 -p PrivateMounts=yes /usr/bin/bash "$d/start"