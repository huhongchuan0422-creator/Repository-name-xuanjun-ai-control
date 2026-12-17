#!/bin/bash
set -eu
/usr/bin/python3 -B - <<'PY'
import json,sys
from pathlib import Path
b=Path('/var/www/wenwenwenyiyiyi.work')
assert (b/'current').resolve().name=='pr122-website-domain-brand-20261212-01'
r=json.loads((b/'transactions/pr122-first-five-be9b5c17.json').read_bytes())
sys.exit({'ROLLED_BACK':51,'PREPARED':52,'ROLLBACK_PENDING':53,'CHECK_FAILED':54}.get(r['state'],55))
PY
