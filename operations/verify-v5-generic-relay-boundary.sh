#!/usr/bin/bash
set -euo pipefail
export LC_ALL=C
test "$(/usr/bin/id -u)" = 0
pid=$(/usr/bin/systemctl show xj-video-settings.service -p MainPID --value)
test "$pid" -gt 1
test "$(/usr/bin/systemctl show xj-video-settings.service -p PrivateNetwork --value)" = yes
group=$(/usr/bin/getent group xj-video-settings | /usr/bin/cut -d: -f3)
test -n "$group"
/usr/bin/awk -v authorized="$group" '$1=="Gid:" {if ($3==authorized) good=1} $1=="Groups:" {for (i=2;i<=NF;i++) if ($i==authorized) good=1} END { exit !good }' "/proc/$pid/status"
test -x /usr/bin/node-22
test ! -e /run/xj-v5-generic-api.sock
test "$(/usr/bin/systemctl show xj-video-settings.service -p MainPID --value)" = "$pid"
