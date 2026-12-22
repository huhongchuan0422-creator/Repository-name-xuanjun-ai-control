#!/usr/bin/bash
set -eu
systemctl is-active --quiet nginx
test -d /var/www/wenwenwenyiyiyi.work/current/public
test "$(df -B1 --output=avail /|tail -1)" -gt 1200000000