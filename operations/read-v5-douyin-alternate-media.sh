#!/usr/bin/bash
set -eu
state=/var/lib/xj-v5-douyin-alternate-media
if [[ ! -f "$state/result" ]] && systemctl is-active --quiet xj-v5-douyin-alternate-media.service; then sleep 12; fi
[[ -f "$state/result" ]] || exit 210
case "$(cat "$state/result")" in
 OFFICIAL_MP4) [[ $(cat /var/lib/xj-v5-douyin-private-probe/bytes) -gt 50000 ]] || exit 211 ;;
 DETAIL_UNAVAILABLE) exit 212 ;;
 MEDIA_INVALID) exit 213 ;;
 DOWNLOAD_DISABLED) exit 214 ;;
 TRANSPORT_FAILED) exit 215 ;;
 *) exit 216 ;;
esac
