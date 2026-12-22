#!/usr/bin/bash
set -eu
t=$(mktemp /run/xjd.XXXXXXXX)
trap 'rm -f "$t"' EXIT
{
df -B1 -T /
stat -f -c 'blocks %b free %f avail %a block %S' /
findmnt -rn -o TARGET,FSTYPE | grep -E 'ext4|xfs|btrfs'
for p in /home/githubrunner /home/admin /var/www/wenwenwenyiyiyi.work /var/tmp /opt/xuanjun-migration-s07 /var/lib/xj-shanghai-publish/runner; do
test -d "$p" || continue
timeout 4 du -xm --max-depth=1 "$p" 2>/dev/null|sort -nr|head -10
done
timeout 8 find / -xdev -type f -size +100M -printf '%s %TY-%Tm-%Td %p\n' 2>/dev/null|sort -nr|head -18
} > "$t"
install -m 600 -o xj-shanghai-publish "$t" /run/xj-disk-sizes-1222
