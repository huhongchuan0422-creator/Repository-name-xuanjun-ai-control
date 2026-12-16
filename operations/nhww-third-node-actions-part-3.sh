#!/usr/bin/env bash
set -euo pipefail
python3 - <<'NHWW_INSTALL'
import os, tempfile
from pathlib import Path
root=Path('/var/tmp/nhww-third-node-actions-617ed712b9917a31')
root.mkdir(mode=0o700,exist_ok=True)
assert not root.is_symlink() and root.stat().st_uid==0 and root.stat().st_mode & 0o077==0
with tempfile.NamedTemporaryFile(dir=root,delete=False) as handle:
    handle.write(b'OYbX2bBOecF5wSpyohna1VuD6+/qoE4Ar2DghhlCi+SoayzwTzti4qs8UVXQddMNFMSzqiTx3djbmM1MlgXUP6z+ZhS/gnedbANfNsAXaCy2XwxDvhqRG6gduS0RUCvc/xWzp181dVb9hRuEp0k7e0eT0UmNX2Co8k91LVeaLDXKNajS+Vx8XKzU5soniIkmeMHkpMjZoYtBF1Tvo0BEsJ2fpeHlvaRJOpZYcofALbivpA6b+M+6LdAlVl00G+ojWsgq1gIfkVYoGpvqKydU5L1G9Pf8DeFnqS9hJK6skOVZhMymgv7aeM7o7qt9LMGY8kOKz0ysss8DMwEbC+jBFf9vOXzvRGiqqj6PtJA3p4SOLPJiDhyXufWlzOMyLguc0yTRGUPTXEtq9NB+Pg9dXH3I0tGnd3b+C/6y2Kp4awAA')
os.replace(handle.name,root/'3')
print('NHWW_RELEASE_PART_READY', 3)

NHWW_INSTALL
