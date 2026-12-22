#!/usr/bin/bash
set -eu
test "$(df -B1 --output=avail /|tail -1)" -gt 1700000000
test -s /var/backups/xj-cold-sh-review-1222/restore.json
test -d /var/www/wenwenwenyiyiyi.work/current/public
systemctl is-active --quiet nginx