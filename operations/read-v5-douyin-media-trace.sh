#!/usr/bin/bash
set -euo pipefail
state=/var/lib/xj-v5-douyin-private-trace
if [[ $(cat /var/lib/xj-v5-douyin-private-probe/status) == OFFICIAL_MP4 ]]; then exit 0; fi
[[ -f "$state/result" ]] || {
 systemctl is-active --quiet xj-v5-douyin-media-trace.service && exit 121
 exit 122
}
grep -q V5_DOUYIN_MEDIA_COMPLETE "$state/phases" && exit 123
grep -q V5_DOUYIN_MEDIA_HTTP_403 "$state/phases" && exit 124
grep -q V5_DOUYIN_MEDIA_HTTP_200 "$state/phases" && exit 125
grep -q V5_DOUYIN_MEDIA_START "$state/phases" && exit 126
grep -q V5_DOUYIN_DETAIL_EMPTY "$state/phases" && exit 127
grep -q V5_DOUYIN_DETAIL_OK "$state/phases" && exit 128
grep -q V5_DOUYIN_DETAIL_START "$state/phases" && exit 129
exit 130
