#!/usr/bin/bash
set -eu
tmp=$(mktemp /run/xjdisk.XXXXXXXX)
trap 'rm -f "$tmp"' EXIT
{
echo "$(df -B1 --output=avail / | tail -1 | tr -d ' ') before"
if ! pgrep -x 'dnf|yum|rpm|packagekitd|dnf-automatic' >/dev/null && test -x /usr/bin/dnf; then
timeout 15 /usr/bin/dnf clean all >&2 || true
fi
echo "$(df -B1 --output=avail / | tail -1 | tr -d ' ') after"
du -xm --max-depth=1 /home/admin/.cache /var/cache 2>/dev/null | sort -nr | head -8
} > "$tmp"
install -m 600 -o xj-shanghai-publish "$tmp" /run/xj-disk-sizes-1222
