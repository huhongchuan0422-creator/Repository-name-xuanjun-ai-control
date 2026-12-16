#!/usr/bin/bash
set -euo pipefail
base=xj-v5-douyin-reference
systemctl is-active --quiet "$base-source.socket" || exit 81
systemctl is-active --quiet "$base-egress.service" || exit 82
state=/var/lib/xj-v5-douyin-private-probe
install -d -m 0700 "$state"
unit=xj-v5-douyin-allowed-probe
if systemctl is-active --quiet "$unit.service"; then exit 0; fi
[[ ! -e "$state/status" ]] || exit 0
systemd-run --quiet --no-block --unit "$unit" -p RuntimeMaxSec=85 -p UMask=0077 \
  /usr/bin/bash -c '
    set -u
    dir=/var/lib/xj-v5-douyin-private-probe
    result=TRANSPORT_FAILED
    if code=$(curl -sS --max-time 66 --unix-socket /run/xj-v5-douyin-reference-source.sock \
      -H "Content-Type: application/json" --data "{\"url\":\"https://www.douyin.com/video/7355643569257991461\"}" \
      -o "$dir/body" -w "%{http_code}" http://localhost/reference-source/douyin); then
      if [[ "$code" == 200 && $(wc -c < "$dir/body") -gt 50000 && $(dd if="$dir/body" bs=1 count=4 skip=4 status=none) == ftyp ]]; then
        result=OFFICIAL_MP4
        wc -c < "$dir/body" > "$dir/bytes"
        sha256sum "$dir/body" | cut -d" " -f1 > "$dir/sha256"
      elif grep -q REFERENCE_SOURCE_MEDIA_INVALID "$dir/body"; then result=MEDIA_INVALID
      elif grep -q REFERENCE_SOURCE_DOWNLOAD_DISABLED "$dir/body"; then result=DOWNLOAD_DISABLED
      elif grep -q REFERENCE_SOURCE_UNAVAILABLE "$dir/body"; then result=DETAIL_UNAVAILABLE
      else result=BAD_SOCKET_RESPONSE
      fi
    fi
    rm -f "$dir/body"
    printf "%s\n" "$result" > "$dir/status.tmp"
    mv "$dir/status.tmp" "$dir/status"
  ' || exit 83
