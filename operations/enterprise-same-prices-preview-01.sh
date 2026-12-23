#!/bin/bash
set -euo pipefail
umask 077
runuser -u xuanjun-customer -- /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
from pathlib import Path
import hashlib,sys,sqlite3,json,os,time
def need(v,n):
 if not v:raise SystemExit(n)
def digest(b):return hashlib.sha256(b).hexdigest()
app=Path('/usr/local/lib/xuanjun-customer-center')
sys.path.insert(0,str(app))
from scripts import shop_prices as shop
root=Path('/var/lib/xuanjun-saas-catalog')
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=rw',uri=True,timeout=10,isolation_level=None)
db.row_factory=sqlite3.Row
origin='d4d00c5d61d9a9cac4590328b37b8caa7ef3d2ddec7c5b521ab67eedc83efa18'
names={'patent-research':'699.00','geo':'999.00','copyright':'199.00','trademark':'99.00'}
stage='preview'
store=shop._store(root)
with store._locked():
 db.execute('BEGIN')
 base,previous,before=shop._current(db,store,recover=False)
 db.rollback()
 if stage in ('preview','apply'):
  need(before==origin and previous['revision']==3,31)
  need(all(not i['checkoutEnabled'] for i in previous['items']),32)
  need(os.access(root/'public',os.W_OK) and os.access(root/'history',os.W_OK),33)
if stage=='preview':sys.exit(0)
def authorized():
 return all(shop.modules()[k]['suggestedCny']==v for k,v in names.items()) and os.geteuid()==986
def migrate(action):
 return shop.migrate(db,root,'enterprise-unified-pricing',int(time.time()),authorize=authorized,operation=action,prior_sha=origin)
if stage=='apply':
 migrate('apply')
elif stage=='rollback':
 migrate('rollback')
 sys.exit(0)
migrate('verify')
old=json.loads((root/'history/3.json').read_bytes())
need(digest((root/'history/3.json').read_bytes())==origin,34)
current=json.loads(store.public.read_bytes())
need(current['revision']==4,35)
rows={i['key']:i for i in current['items']}
need(len(rows)==36 and all(rows[i['key']]==i for i in old['items'] if i['key'] not in names),36)
need(all(rows[k]['listed'] and not rows[k]['checkoutEnabled'] and rows[k]['prices']==shop._prices(v,'7.20') for k,v in names.items()),37)
PY