#!/usr/bin/bash
set -euo pipefail
test "$(/usr/bin/id -u)" = 0
/usr/sbin/nginx -t
/usr/bin/systemctl is-active --quiet xj-video-settings.service xj-v5-magpie.service
/usr/bin/curl --noproxy '*' --silent --fail --max-time 8 --output /dev/null http://127.0.0.1:3425/api/hello
