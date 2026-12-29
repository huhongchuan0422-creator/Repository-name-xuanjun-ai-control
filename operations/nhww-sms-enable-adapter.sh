#!/usr/bin/env bash
set -euo pipefail
umask 077
exec 9>/run/lock/nhww-maintenance.lock
flock -n 9
adapter=/opt/nhww-sms-runtime/54528f557d24e3a9df555d9e821f012c08db3b7a/aliyun-sms-adapter.mjs
test -f "$adapter"
test -f /etc/nhww-sms/alibaba.env
grep -q 'NC_PUBLIC_SMS_ADAPTER' /opt/nhww/current/backend/public-identity.mjs
grep -q 'verifySubmissionPhone' /opt/nhww/current/backend/server.mjs
pid=$(systemctl show nhww.service -p MainPID --value)
test "$pid" -gt 1
runtime=$(readlink -e "/proc/$pid/exe")
test -x "$runtime"
/usr/bin/python3 -IB - <<'PY'
import os, pwd, re, stat
from pathlib import Path

source = Path('/var/tmp/nhww-sms-credential-intake/templates.env')
fd = os.open(source, os.O_RDONLY | os.O_NOFOLLOW)
with os.fdopen(fd, 'rb') as f:
    info = os.fstat(f.fileno())
    if not stat.S_ISREG(info.st_mode) or info.st_uid != pwd.getpwnam('xj-shanghai-publish').pw_uid or stat.S_IMODE(info.st_mode) != 0o600:
        raise SystemExit('SMS_TEMPLATE_SOURCE_INVALID')
    raw = f.read(1024)
text = raw.decode('utf-8')
if not re.fullmatch(r'NC_SMS_SIGN_NAME=[\u4e00-\u9fff]{2,18}\nNC_SMS_TEMPLATE_SUBMISSION=SMS_[0-9]+\nNC_SMS_TEMPLATE_STAFF=SMS_[0-9]+\nNC_SMS_TEMPLATE_REPLY=SMS_[0-9]+\n', text):
    raise SystemExit('SMS_TEMPLATE_CONFIGURATION_INVALID')
for name, value in [('templates.env', raw), ('verification-key', os.urandom(32))]:
    file = Path('/etc/nhww-sms') / name
    if not file.exists():
        with file.open('xb') as out:
            out.write(value)
PY
dir=/etc/systemd/system/nhww.service.d
install -d -m 0755 "$dir"
dropin="$dir/82-sms-adapter.conf"
test ! -e "$dropin"
cat >"$dropin" <<EOF
[Service]
EnvironmentFile=/etc/nhww-sms/alibaba.env
EnvironmentFile=/etc/nhww-sms/templates.env
LoadCredential=nhww-sms-verification:/etc/nhww-sms/verification-key
StateDirectory=nhww-sms
StateDirectoryMode=0700
Environment=NC_PUBLIC_SMS_ADAPTER=$adapter
Environment=NC_SMS_DB_PATH=/var/lib/nhww-sms/codes.db
Environment=NC_SMS_SECRET_FILE=%d/nhww-sms-verification
ExecStartPre=$runtime $adapter
EOF
rollback() {
  rm -f -- "$dropin"
  systemctl daemon-reload
  systemctl restart nhww.service
}
trap rollback ERR
systemctl daemon-reload
systemctl restart nhww.service
for attempt in 1 2 3 4 5; do
  if curl --fail --silent --max-time 5 https://xuanjunai.xin/nhww/api/public/session |
    python3 -c 'import json,sys; p=json.load(sys.stdin); sys.exit(0 if p.get("smsAvailable") is True else 1)' 2>/dev/null &&
    test -f /var/lib/nhww-sms/codes.db; then
    trap - ERR
    printf 'NHWW SMS adapter initialized and public capability verified\n'
    exit 0
  fi
  sleep 2
done
rollback
trap - ERR
exit 1
