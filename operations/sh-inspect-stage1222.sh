#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjcare.XXXXXXXX)
cat > "$d/job" <<'PY'
import os,glob,subprocess,stat
from pathlib import Path as P
for root in ['/root/official-site-alias-review-kja2v3kd','/var/lib/xj-cloud-release-intake/pr122-first-five-x7bigg0u']:
 for p in P(root).rglob('*'):
  if p.is_file(): print(p.name[:50],p.stat().st_size)
os.chdir('/var/www/wenwenwenyiyiyi.work')
print(os.readlink('current'))
os.system("ls -lt transactions|head -4;ls -la /home/githubrunner/actions-runner/_work/_update|head -6; df -B1 --output=avail /")
for p in P('releases').glob('pr122-*'):
 if (p/'public').is_dir() and len(list((p/'public').iterdir()))>12:
  print(p.name, len(list((p/'public').rglob('*'))))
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