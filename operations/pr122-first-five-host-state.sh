#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import hashlib,json,sys
from pathlib import Path
base=Path('/var/www/wenwenwenyiyiyi.work')
name='pr122-first-five-be9b5c17'
j=base/'transactions'/(name+'.json')
r=base/'releases'/name
s=base/('.staging-'+name)
src=Path('/var/lib/xj-shanghai-publish/runner/_work/_temp/pr122-first-five-xztjgfkh')
cur=(base/'current').resolve().name
if cur==name: sys.exit(21)
if cur!='pr122-website-domain-brand-20261212-01': sys.exit(22)
if j.is_file():
    state=json.loads(j.read_bytes()).get('state')
    sys.exit({'PREPARED':23,'PREPARE_INTENT':24,'HOLD_PARTIAL':25}.get(state,26))
if r.exists() or s.exists(): sys.exit(27)
if not (src/'bundle/candidate-manifest.json').is_file() or not (src/'source.tar.gz').is_file(): sys.exit(28)
if not hasattr(hashlib,'file_digest'): sys.exit(29)
if not Path('/var/lib/xj-cloud-release-intake').is_dir(): sys.exit(30)
sys.exit(31)
PY
