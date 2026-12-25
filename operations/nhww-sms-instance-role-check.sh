#!/usr/bin/env bash
set -euo pipefail

base=http://100.100.100.200/latest
token=$(curl --noproxy '*' --silent --show-error --fail --max-time 4 -X PUT \
  -H 'X-aliyun-ecs-metadata-token-ttl-seconds: 60' "$base/api/token")
test -n "$token"
status=$(curl --noproxy '*' --silent --show-error --max-time 4 --output /dev/null \
  --write-out '%{http_code}' -H "X-aliyun-ecs-metadata-token: $token" \
  "$base/meta-data/ram/security-credentials/")
# A 404 confirms the ECS host has no instance profile at this endpoint.
test "$status" = 404
