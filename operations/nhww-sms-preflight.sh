#!/usr/bin/env bash
set -euo pipefail

root=$(readlink -e /opt/nhww/current)
test -f "$root/backend/server.mjs"
printf 'server_sha256=%s\n' "$(sha256sum "$root/backend/server.mjs" | cut -d ' ' -f 1)"
printf 'identity_sha256=%s\n' "$(sha256sum "$root/backend/public-identity.mjs" | cut -d ' ' -f 1)"
printf 'node_version=%s\n' "$(node --version)"

for name in case-notices aliyun-sms-adapter; do
  if test -f "$root/backend/$name.mjs"; then
    printf '%s=present\n' "$name"
  else
    printf '%s=absent\n' "$name"
  fi
done

curl --fail --silent --show-error --max-time 8 \
  https://xuanjunai.xin/nhww/api/public/session |
  python3 -c 'import json,sys; p=json.load(sys.stdin); print(json.dumps({key:p[key] for key in ("smsAvailable","requireSubmissionPhone")}))'
