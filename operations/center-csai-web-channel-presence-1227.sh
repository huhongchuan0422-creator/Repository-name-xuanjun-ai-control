#!/bin/bash
set -euo pipefail
umask 077
systemctl is-active --quiet xuanjun-customer-center.service
systemd-run --quiet --wait --pipe --collect --uid=xuanjun-customer --property=UMask=0077 --property=PrivateNetwork=yes --property=NoNewPrivileges=yes --property=ProtectSystem=strict --property=ReadWritePaths=/var/lib/xuanjun-customer-center --property=LoadCredential=runtime.json:/etc/xuanjun-customer-center/runtime.json /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sys,json,os,sqlite3,hashlib
from pathlib import Path
sys.path.insert(0,'/usr/local/lib/xuanjun-customer-center')
from scripts import pr122_customer_ops as ops
cfg=json.loads((Path(os.environ['CREDENTIALS_DIRECTORY'])/'runtime.json').read_bytes())
c=ops.factory(cfg,defer_delivery=True)
db=c.db
db.execute('pragma query_only=on')
from pathlib import Path
core=Path('/usr/local/lib/xuanjun-customer-center/scripts/pr122_customer_http.py').read_text()
active=ops.runtime_profile(cfg)
methods=all(callable(getattr(c,x,None)) for x in ('message','messages','binding_challenge','channel_event','confirm_link','unlink'))
providers=cfg.get('providers',{})
bits=[methods,'webhooks/telegram' in core and 'webhooks/feishu' in core,'telegram' in providers,'feishu' in providers,active==ops.FULL,active==ops.GEO_TRIAL]
raise SystemExit(100+sum(1<<i for i,x in enumerate(bits) if x))
PY