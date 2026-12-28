#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
import json
from pathlib import Path

path=Path('/var/lib/xuanjun-saas-catalog/public/catalog.json')
if path.resolve()!=path or not path.is_file() or path.stat().st_size>1024*1024:
    raise SystemExit(70)
data=json.loads(path.read_bytes())
items=data.get('items')
if type(data.get('revision')) is not int or type(items) is not list:
    raise SystemExit(71)
published={row['key']:row for row in items}
if len(published)!=len(items):
    raise SystemExit(72)
products=(('patent-research','usage'),('trademark','usage'),('copyright','usage'),('geo','monthly'))
mask=0
for index,(name,mode) in enumerate(products):
    item=published.get(name)
    if item is None or item.get('billingMode')!=mode or type(item.get('checkoutEnabled')) is not bool:
        raise SystemExit(73+index)
    if item['checkoutEnabled']:
        mask|=1<<index
if mask:
    raise SystemExit(80+mask)
print('VERIFIED_FOUR_PUBLISHED_SERVICE_MODES_CHECKOUTS_CLOSED')
PY
