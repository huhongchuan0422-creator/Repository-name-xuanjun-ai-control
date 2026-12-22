#!/usr/bin/bash
set -eu
tmp=$(mktemp /run/xjdisk.XXXXXXXX)
trap 'rm -f "$tmp"' EXIT
{
df -B1 --output=avail /
for p in /home/* /root /var/lib/xj-*-ops /var/lib/xj-shanghai-publish; do
timeout 2 du -xm --max-depth=1 "$p" 2>/dev/null | sort -nr | head -7
done
timeout 6 du -xm --max-depth=1 /tmp /var/tmp /var/www 2>/dev/null | sort -nr | head -20
} > "$tmp"
install -m 600 -o xj-shanghai-publish "$tmp" /run/xj-disk-sizes-1222
