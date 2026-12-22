#!/usr/bin/bash
set -eu
t=$(mktemp /run/xjd.XXXXXXXX)
trap 'rm -f "$t"' EXIT
{
date -u
command -v zstd mksquashfs tar gzip || true
ps -C du,find -o etimes,comm,stat || true
ls -ld /run/xjscan.* /run/xjscan.*/out || true
for p in /var/www/wenwenwenyiyiyi.work /var/lib/xj-cloud-release-intake /home/githubrunner/actions-runner /root/official-site-market-review-*; do
echo "$p"
ls -ltA "$p" 2>/dev/null|head -22|awk '{print $3,$5,$6,$7,$8,$9}'
done
} > "$t"
install -m 600 -o xj-shanghai-publish "$t" /run/xj-disk-sizes-1222