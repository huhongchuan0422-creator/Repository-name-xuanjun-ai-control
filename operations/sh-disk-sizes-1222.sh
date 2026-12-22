#!/usr/bin/bash
set -eu
tmp=$(mktemp /run/xjdisk.XXXXXXXX)
trap 'rm -f "$tmp"' EXIT
{
df -B1 --output=avail /
du -x -m --max-depth=2 / 2>/dev/null | sort -nr | head -30
du -xm --max-depth=2 /var/lib /var/cache /root/.cache /var/log 2>/dev/null | sort -nr | head -25
journalctl --disk-usage
} > "$tmp"
install -m 600 -o xj-shanghai-publish "$tmp" /run/xj-disk-sizes-1222
