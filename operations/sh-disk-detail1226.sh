#!/bin/bash
set -eu
t=$(mktemp /run/xjdisk.XXXXXX)
trap 'rm -f "$t"' EXIT
{
df -B1 /
ls -ld /tmp/xj-shanghai-runner.* /tmp/v5-magpie-* /root/.cache/prompt_scanner/models /var/cache/dnf 2>/dev/null || true
for p in /tmp/xj-shanghai-runner.* /tmp/v5-magpie-* /var/cache/dnf /home/xuanjun_dev/.cache/node /root/.cache/prompt_scanner/models /home/admin/.cache/prompt_scanner/models; do
timeout 2 du -xm --max-depth=1 "$p" 2>/dev/null |sort -nr|head -10
done
} > "$t"
install -m 600 -o xj-shanghai-publish "$t" /run/xj-disk-sizes-1222