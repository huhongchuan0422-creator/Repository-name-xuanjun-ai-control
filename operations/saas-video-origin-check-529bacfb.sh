#!/bin/bash
set -euo pipefail
exec 9>/run/xj-v5-saas-install.lock
flock -n 9
unit=xj-v5-saas-video.service
systemctl is-active --quiet "$unit"
main=$(systemctl show --value -p MainPID "$unit")
test "$main" -gt 1
target=/opt/xj-v5-saas-ef480ceb84dfdb68800aa816a14ecff350a15bcfd88722c56a4483432e603374/authorization.cjs
test "$(sha256sum "/proc/$main/root$target" | cut -d' ' -f1)" = a2ccc8437bb065c482fd0c539c048da8ab1b4f2409fc4d903a99e468cf105071
test -f /etc/systemd/system/xj-v5-saas-video.service.d/61-saas-origin.conf
test "$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' -X POST -H 'Origin: http://127.0.0.1:18199' -H 'X-Cut-Probe: 1' http://127.0.0.1:18199/cut-status)" = 403
