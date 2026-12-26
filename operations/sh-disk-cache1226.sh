#!/bin/bash
set -eu
t=$(mktemp /run/xjdisk.XXXXXX)
trap 'rm -f "$t"' EXIT
{
df -B1 /
for p in /home/*/.cache /root/.cache /var/cache /var/tmp /tmp /home/githubrunner/actions-runner/_work; do
timeout 2 du -xm --max-depth=1 "$p" 2>/dev/null |sort -nr|head -5
done
} > "$t"
install -m 600 -o xj-shanghai-publish "$t" /run/xj-disk-sizes-1222