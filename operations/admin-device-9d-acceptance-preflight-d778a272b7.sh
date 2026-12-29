#!/bin/bash
set -eu
unit=xj-preview-9d08541e.service
systemctl is-active --quiet "$unit" || exit 41
socket=/run/xj-preview-9d08541e/admin.sock
test -S "$socket" || exit 42
status=$(curl --noproxy '*' --silent --show-error --max-time 5 --unix-socket "$socket" -H 'Host: xuanjunai.xin' -o /dev/null -w '%{http_code}' http://localhost/customer/center/management/)
if [ "$status" != 303 ]; then exit 43; fi
if [ "$(systemctl show "$unit" -p RestrictAddressFamilies --value)" = AF_UNIX ]; then
  echo 'PRECHECK: candidate admin responds; outbound IP unavailable in candidate unit; real provider acceptance not run'
  exit 44
fi
echo 'PRECHECK: candidate admin responds; provider intake still requires end-to-end validation'
