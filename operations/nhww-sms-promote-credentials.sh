#!/usr/bin/env bash
set -euo pipefail
/usr/bin/python3 -IB - <<'PY'
import json, os, pwd, re, stat, tempfile
from pathlib import Path

publisher_uid = pwd.getpwnam('xj-shanghai-publish').pw_uid
source = Path('/var/tmp/nhww-sms-credential-intake')
directory = os.open(source, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
try:
    info = os.fstat(directory)
    if info.st_uid != publisher_uid or stat.S_IMODE(info.st_mode) != 0o700:
        raise SystemExit('SMS_INTAKE_OWNER_INVALID')
    fd = os.open('pending.json', os.O_RDONLY | os.O_NOFOLLOW, dir_fd=directory)
    with os.fdopen(fd, 'rb') as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_uid != publisher_uid or stat.S_IMODE(info.st_mode) != 0o600:
            raise SystemExit('SMS_INTAKE_FILE_INVALID')
        payload = json.loads(stream.read(1024))
    identifier = payload.get('accessKeyId', '')
    secret = payload.get('accessKeySecret', '')
    if not all(isinstance(value, str) and re.fullmatch(r'[A-Za-z0-9]{16,128}', value) for value in (identifier, secret)):
        raise SystemExit('SMS_CREDENTIAL_FORMAT_INVALID')
    target = Path('/etc/nhww-sms')
    target.mkdir(mode=0o700, exist_ok=True)
    info = target.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid or stat.S_IMODE(info.st_mode) != 0o700:
        raise SystemExit('SMS_CONFIG_DIRECTORY_INVALID')
    config = target / 'alibaba.env'
    with tempfile.NamedTemporaryFile(dir=target, mode='w', delete=False) as stream:
        stream.write('ALIBABA_CLOUD_ACCESS_KEY_ID=' + identifier + '\n')
        stream.write('ALIBABA_CLOUD_ACCESS_KEY_SECRET=' + secret + '\n')
        stream.flush()
        os.fsync(stream.fileno())
    try:
        os.link(stream.name, config, follow_symlinks=False)
    finally:
        os.unlink(stream.name)
    os.unlink('pending.json', dir_fd=directory)
finally:
    os.close(directory)
print('NHWW SMS credentials installed in root-only configuration')
PY
