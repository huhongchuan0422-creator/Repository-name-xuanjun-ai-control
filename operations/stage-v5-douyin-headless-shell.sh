#!/usr/bin/bash
set -euo pipefail
dir=/opt/xj-v5-douyin-browser-1.66.0
export PLAYWRIGHT_BROWSERS_PATH="$dir/browsers"
export PLAYWRIGHT_DOWNLOAD_CONNECTION_TIMEOUT=20000
timeout 45 /usr/bin/node-22 "$dir/playwright-core/cli.js" install chromium --only-shell || exit 181
binary=$(find "$dir/browsers" -type f -name chrome-headless-shell -path '*/chromium_headless_shell-*/*' -print -quit)
[[ -n "$binary" && -x "$binary" ]] || exit 182
ldd "$binary" | grep -q 'not found' && exit 183
install -d -m 0755 /opt/xj-v5-douyin-reference-v1
printf '%s\n' "$binary" > /opt/xj-v5-douyin-reference-v1/headless-shell.path
