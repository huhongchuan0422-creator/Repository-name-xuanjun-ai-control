#!/usr/bin/env bash
set -euo pipefail
test -f /etc/nhww-sms/alibaba.env
root=/opt/nhww-sms-runtime
revision=54528f557d24e3a9df555d9e821f012c08db3b7a
digest=ef80b6d855307d14dd647d066d8705076255bc83d42e5141624f95f30776d330
install -d -m 0755 "$root"
stage=$(mktemp -d "$root/.stage.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
source=/var/tmp/nhww-sms-credential-intake/runtime.tgz
test -f "$source" && test ! -L "$source"
cp -- "$source" "$stage/runtime.tgz"
printf '%s  %s\n' "$digest" "$stage/runtime.tgz" | sha256sum --check --status
tar -xzf "$stage/runtime.tgz" --no-same-owner -C "$stage"
rm -- "$stage/runtime.tgz"
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
runtime=$(readlink -e "/proc/$pid/exe")
for file in "$stage/"*.mjs; do
  "$runtime" --check "$file"
done
chmod 0755 "$stage"
test ! -e "$root/$revision"
mv -T -- "$stage" "$root/$revision"
trap - EXIT
printf 'NHWW SMS runtime installed for %s\n' "$revision"
