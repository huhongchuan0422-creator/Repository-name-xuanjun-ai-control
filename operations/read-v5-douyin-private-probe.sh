#!/usr/bin/bash
set -euo pipefail
state=/var/lib/xj-v5-douyin-private-probe
if [[ ! -f "$state/status" ]]; then
  systemctl is-active --quiet xj-v5-douyin-allowed-probe.service && exit 90
  systemctl is-active --quiet xj-v5-douyin-reference-source.socket || exit 81
  systemctl is-active --quiet xj-v5-douyin-reference-egress.service || exit 82
  exit 91
fi
case "$(cat "$state/status")" in
 OFFICIAL_MP4)
   [[ $(cat "$state/bytes") -gt 50000 && $(cat "$state/sha256") =~ ^[a-f0-9]{64}$ ]] || exit 97 ;;
 DETAIL_UNAVAILABLE) exit 92 ;;
 MEDIA_INVALID) exit 93 ;;
 DOWNLOAD_DISABLED) exit 94 ;;
 TRANSPORT_FAILED) exit 95 ;;
 *) exit 96 ;;
esac
