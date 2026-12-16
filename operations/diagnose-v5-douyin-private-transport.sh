#!/usr/bin/bash
set -euo pipefail
service=xj-v5-douyin-reference-source.service
systemctl is-active --quiet xj-v5-douyin-reference-source.socket || exit 110
systemctl is-active --quiet xj-v5-douyin-reference-egress.service || exit 111
logs=$(journalctl -u "$service" -n 30 --no-pager -o cat)
if grep -q V5_REFERENCE_SOURCE_REQUIRES_PRIVATE_SOCKET_AND_TLS_PROXY <<<"$logs"; then exit 112; fi
if grep -q V5_REFERENCE_SOURCE_START_FAILED <<<"$logs"; then exit 113; fi
if grep -q 'status=226/NAMESPACE' <<<"$logs"; then exit 114; fi
if grep -q 'start request repeated too quickly' <<<"$logs"; then exit 115; fi
code=$(curl -fsS --max-time 8 --proxy http://127.0.0.1:3436 --noproxy '' \
 -o /dev/null -w '%{http_code}' https://www.douyin.com/video/7355643569257991461) || exit 116
[[ "$code" == 200 ]] || exit 117
code=$(curl -sS --max-time 12 --unix-socket /run/xj-v5-douyin-reference-source.sock \
 -o /dev/null -w '%{http_code}' http://localhost/reference-source/douyin) || exit 118
[[ "$code" == 404 ]] || exit 119
