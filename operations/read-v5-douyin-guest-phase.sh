#!/usr/bin/bash
set -euo pipefail
phases=/var/lib/xj-v5-douyin-private-trace-v2/phases
[[ -r "$phases" ]] || exit 120
grep -q '^V5_DOUYIN_DETAIL_RESPONSE$' "$phases" && exit 131
grep -q '^V5_DOUYIN_DETAIL_NAVIGATED$' "$phases" && exit 132
grep -q '^V5_DOUYIN_DETAIL_PAGE$' "$phases" && exit 133
grep -q '^V5_DOUYIN_DETAIL_CONTEXT$' "$phases" && exit 134
exit 135
