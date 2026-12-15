#!/usr/bin/bash
set -euo pipefail
umask 077
source=/home/admin/v5/private-renderer/dist
target=/opt/xj-v5-render-contract-bb67816f
test "$(/usr/bin/id -u)" = 0
test "$(/usr/bin/stat -c '%U:%a' /opt)" = root:755
test "$(/usr/bin/readlink -f /opt)" = /opt
verify() {
  local d=$1
  (
    cd "$d"
    printf '%s\n' '22b6e688e918140706797e779df7b173501397a89b7b6170556d3b6026e43652  render-contract.js' 'bb67816ff15e92c142022f7ef8049e8bddf7adf68cd2f6c7eb4122277031e233  render-effects-contract.js' | /usr/bin/sha256sum -c --status
    test ! -L render-contract.js && test ! -L render-effects-contract.js
  )
}
exec 9>/run/xj-v5-render-contract-stage.lock
/usr/bin/flock -x 9
if test ! -e "$target" && test ! -L "$target"; then
  verify "$source"
  temp=$(/usr/bin/mktemp -d /opt/.xj-v5-render-contract.XXXXXXXX)
  remove_temp() {
    test -z "${temp:-}" || { /usr/bin/rm -f -- "$temp/render-contract.js" "$temp/render-effects-contract.js"; /usr/bin/rmdir -- "$temp"; }
  }
  trap remove_temp EXIT
  /usr/bin/install -m 0644 "$source/render-contract.js" "$source/render-effects-contract.js" "$temp/"
  verify "$temp"
  /usr/bin/chmod 0755 "$temp"
  /usr/bin/mv -T -- "$temp" "$target"
  temp=
fi
test "$(/usr/bin/readlink -f "$target")" = "$target"
test "$(/usr/bin/stat -c '%U:%a' "$target")" = root:755
verify "$target"
for f in render-contract.js render-effects-contract.js; do
  test "$(/usr/bin/stat -c '%U:%a:%h' "$target/$f")" = root:644:1
done
/usr/bin/systemd-run --wait --pipe --collect --quiet -p DynamicUser=yes -p ProtectHome=yes -p ProtectSystem=strict -p PrivateNetwork=yes -p NoNewPrivileges=yes -p TimeoutStartSec=5 /usr/bin/node-22 -e 'const c=require(process.argv[1]); if(typeof c.validateJob!=="function"||typeof c.receiptMatches!=="function")process.exit(2)' "$target/render-effects-contract.js"
