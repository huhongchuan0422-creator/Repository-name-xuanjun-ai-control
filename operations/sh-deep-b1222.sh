#!/usr/bin/bash
set -eu
d=$(mktemp -d /run/xjscan.XXXXXXXX)
cat > "$d/run" <<'EOF'
#!/usr/bin/bash
set -eu
cd "$(dirname "$0")"
{
date -u
df -hT / /mnt/btrfs-workspace 2>/dev/null || true
losetup -l -n -O NAME,BACK-FILE | head
du -xm --max-depth=2 /var/www/wenwenwenyiyiyi.work /home/githubrunner/actions-runner /root/official-site-*-review-* /var/lib/xj-cloud-release-intake /opt/xuanjun-migration-s07/releases 2>/dev/null | sort -rn | head -55
find /var/www/wenwenwenyiyiyi.work /home/githubrunner/actions-runner /root/official-site-*-review-* /var/lib/xj-cloud-release-intake /opt/xuanjun-migration-s07/releases -xdev -type f -size +120M -printf '%b %TY-%Tm-%Td %p\n' 2>/dev/null|sort -nr|head -20
} > out
install -m 600 -o xj-shanghai-publish out /run/xj-disk-sizes-1222
rm -f out run
rmdir "$PWD"
EOF
systemd-run --quiet --collect --property=RuntimeMaxSec=600 --property=Nice=15 /usr/bin/bash "$d/run"
