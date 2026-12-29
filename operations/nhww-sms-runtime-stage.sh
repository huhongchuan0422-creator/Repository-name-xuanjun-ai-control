#!/usr/bin/env bash
set -euo pipefail
test -f /etc/nhww-sms/alibaba.env
root=/opt/nhww-sms-runtime
revision=f02961a5934056c534e515acb95a04cc6c9a6f3f
install -d -m 0755 "$root"
stage=$(mktemp -d "$root/.stage.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
base="https://raw.githubusercontent.com/huhongchuan0422-creator/Repository-name-xuanjun-ai-control/$revision/jobs/nhww-sms"
for file in aliyun-sms-adapter.mjs aliyun-sms-transport.mjs submission-sms.mjs package.json package-lock.json; do
  curl --proto '=https' --fail --silent --show-error --max-time 15 "$base/$file" --output "$stage/$file"
done
npm ci --prefix "$stage" --ignore-scripts --no-audit --no-fund >/dev/null
for file in "$stage/"*.mjs; do
  node --check "$file"
done
chmod 0755 "$stage"
test ! -e "$root/$revision"
mv -T -- "$stage" "$root/$revision"
trap - EXIT
printf 'NHWW SMS runtime installed for %s\n' "$revision"
