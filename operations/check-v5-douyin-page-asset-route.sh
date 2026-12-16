#!/usr/bin/bash
set -eu
host=lf-waf-js.byted-static.com
asset=https://$host/obj/waf-jschallenge/out-sha256.js
timeout 5 getent ahostsv4 "$host" >/dev/null || exit 161
curl -fsS --noproxy '*' --connect-timeout 7 --max-time 13 -o /dev/null "$asset" || exit 162
rc=0
code=$(curl -sS --noproxy '' --proxy http://127.0.0.1:3436 --connect-timeout 7 --max-time 13 -o /dev/null -w '%{http_code}' "$asset") || rc=$?
case "$rc" in
 0) [[ "$code" == 200 ]] || exit 163 ;;
 28) exit 164 ;;
 35|60) exit 165 ;;
 56) exit 166 ;;
 *) exit 167 ;;
esac
