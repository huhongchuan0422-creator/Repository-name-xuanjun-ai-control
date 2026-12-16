#!/usr/bin/bash
set -euo pipefail
proxy=http://127.0.0.1:3436
check() {
 local code="$1" url="$2"
 curl -fsS --retry 1 --retry-max-time 15 --proxy "$proxy" --noproxy '' \
  --connect-timeout 4 --max-time 8 -o /dev/null "$url" || exit "$code"
}
check 221 'https://open.douyin.com/player/video?vid=7356906132482428172&autoplay=0'
check 222 'https://lf-c-flwb.bytetos.com/obj/rc-client-security/c-webmssdk/1.0.0.22/webmssdk.js'
check 223 'https://lf-developer-cdn.open-douyin.com/obj/open-platform-scm/open_douyin_sdk_demo/static/js/video.0770dd9d.js'
check 224 'https://www.douyin.com/video/7356906132482428172'
