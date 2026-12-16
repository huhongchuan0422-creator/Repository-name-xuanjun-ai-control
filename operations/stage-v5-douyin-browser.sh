#!/usr/bin/bash
set -euo pipefail
umask 022
dir=/opt/xj-v5-douyin-browser-1.66.0
install -d -m 0755 "$dir"
exec 9>"$dir/.install.lock"
flock -x 9
if [[ ! -f "$dir/playwright-core/cli.js" ]]; then
  pk=$(mktemp -d)
  trap 'rm -f "$pk/npm.tgz"; rmdir "$pk"' EXIT
  curl -fsS --retry 1 --max-time 25 \
    https://registry.npmjs.org/playwright-core/-/playwright-core-1.66.0.tgz \
    -o "$pk/npm.tgz" || exit 41
  actual=$(openssl dgst -sha512 -binary "$pk/npm.tgz" | openssl base64 -A)
  [[ "$actual" == 'VjAtmvoI0E5oNYeas7l4sVNybr2Q0fW67YLQGdXQgYvG4YV2DivtSDRaKnVuJuRYhqE6lBs/Mbq7B0FELupSjA==' ]] || exit 42
  install -d -m 0755 "$dir/playwright-core"
  tar --no-same-owner --strip-components=1 -xzf "$pk/npm.tgz" -C "$dir/playwright-core" || exit 43
fi
export PLAYWRIGHT_BROWSERS_PATH="$dir/browsers"
export PLAYWRIGHT_DOWNLOAD_CONNECTION_TIMEOUT=25000
timeout 95 /usr/bin/node-22 "$dir/playwright-core/cli.js" install chromium --no-shell || exit 44
binary=$(/usr/bin/node-22 -e 'process.stdout.write(require(process.argv[1]).chromium.executablePath())' "$dir/playwright-core")
[[ "$binary" == "$dir"/browsers/* && -x "$binary" ]] || exit 45
ldd "$binary" | grep -q 'not found' && exit 46
"$binary" --version >/dev/null || exit 47
