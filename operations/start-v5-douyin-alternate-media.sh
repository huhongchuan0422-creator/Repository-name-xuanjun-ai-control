#!/usr/bin/bash
set -euo pipefail
egress=xj-v5-douyin-reference-egress.service
unit=/etc/systemd/system/$egress
state=/var/lib/xj-v5-douyin-alternate-media
install -d -m 0700 "$state"
grep -q 'open.douyin.com/player/video' /opt/xj-v5-douyin-reference-v1/douyin-guest-inspector.cjs || exit 205
[[ ! -f "$state/result" ]] || exit 0
systemctl is-active --quiet xj-v5-douyin-alternate-media.service && exit 0
if ! grep '^ExecStart=' "$unit" | grep -qw 'v11-colds.douyinvod.com'; then
 backup=$(mktemp -d /var/backups/v5-douyin-alternate.XXXXXXXX)
 cp "$unit" "$backup/egress.service"
 sed -i '/^ExecStart=/s/$/ v11-colds.douyinvod.com/' "$unit"
 if ! systemd-analyze verify "$unit" || ! systemctl daemon-reload || ! systemctl restart "$egress"; then
  install -m 0644 "$backup/egress.service" "$unit"
  systemctl daemon-reload
  systemctl restart "$egress"
  exit 206
 fi
fi
systemd-run --quiet --no-block --unit xj-v5-douyin-alternate-media -p RuntimeMaxSec=94 -p UMask=0077 \
 /usr/bin/bash -c '
  s=/var/lib/xj-v5-douyin-alternate-media
  marker=/var/lib/xj-v5-douyin-private-probe
  install -d -m 0700 "$marker"
  rc=0
  http=$(curl -sS --max-time 75 --unix-socket /run/xj-v5-douyin-reference-source.sock \
   -H "Content-Type: application/json" --data "{\"url\":\"https://www.douyin.com/video/7356906132482428172\"}" \
   -o "$s/body" -w "%{http_code}" http://localhost/reference-source/douyin 2>/dev/null) || rc=$?
  result=UNKNOWN
  if [[ "$rc" == 0 && "$http" == 200 && $(wc -c < "$s/body") -gt 50000 && $(dd if="$s/body" bs=1 count=4 skip=4 status=none) == ftyp ]]; then
   result=OFFICIAL_MP4
   wc -c < "$s/body" > "$marker/bytes"
   sha256sum "$s/body" | cut -d" " -f1 > "$marker/sha256"
   printf "OFFICIAL_MP4\n" > "$marker/status.tmp"
   mv "$marker/status.tmp" "$marker/status"
  elif [[ "$rc" != 0 ]]; then result=TRANSPORT_FAILED
  elif grep -q REFERENCE_SOURCE_UNAVAILABLE "$s/body"; then result=DETAIL_UNAVAILABLE
  elif grep -q REFERENCE_SOURCE_MEDIA_INVALID "$s/body"; then result=MEDIA_INVALID
  elif grep -q REFERENCE_SOURCE_DOWNLOAD_DISABLED "$s/body"; then result=DOWNLOAD_DISABLED
  fi
  rm -f "$s/body"
  printf "%s\n" "$result" > "$s/result.tmp"
  mv "$s/result.tmp" "$s/result"
 '
