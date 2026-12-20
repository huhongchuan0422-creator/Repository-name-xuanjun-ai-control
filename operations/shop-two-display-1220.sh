#!/bin/bash
set -eu
umask 077
/usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import os,pwd,sys,sqlite3,hashlib,json,time
from pathlib import Path
def need(ok,code):
    if not ok:raise SystemExit(code)
acct=pwd.getpwnam('xuanjun-customer')
need(acct.pw_uid==986,10)
os.setgroups([]);os.setgid(acct.pw_gid);os.setuid(acct.pw_uid)
app=Path('/usr/local/lib/xuanjun-customer-center')
sys.path.insert(0,str(app))
from scripts import shop_management as service
from scripts import shop_prices as prices
root=Path('/var/lib/xuanjun-saas-catalog')
db=Path('/var/lib/xuanjun-customer-center/center.sqlite')
need(db.is_file() and db.resolve()==db and db.stat().st_uid==os.getuid(),11)
con=sqlite3.connect(db.as_uri()+'?mode=rw',uri=True,isolation_level=None,timeout=5)
class Context:pass
c=Context()
c.db=con
def guard():
    need(con.execute("SELECT v FROM settings WHERE k='maintenance'").fetchone()==('0',),13)
    manager=con.execute("SELECT v FROM settings WHERE k='shop_manager_v1'").fetchone()
    need(manager and service.manager(c,json.loads(manager[0])['user_id']),14)
    need(hashlib.sha256((root/'history/0.json').read_bytes()).hexdigest()=='ab0a75ab7983b6dd426ab06682750d415c2428d61cf8b4d9e99d093a9f1c4aea',15)
try:
    approved=[dict(action='price',revision=0,key='geo',billingMode='monthly',listed=True,cny='499.00',fx='7.20'),
              dict(action='price',revision=1,key='patent-research',billingMode='usage',listed=True,cny='699.00',fx='7.20')]
    actor='authorized-product-price-1220'
    status=prices.catalog(con,root,authorize=guard)
    need(0<=status['revision']<=2 and len(status['items'])==13,16)
    for change in approved:
        if change['revision']<status['revision']:
            row=con.execute('SELECT actor,event FROM shop_price_history WHERE revision=?',(change['revision']+1,)).fetchone()
            need(row and row[0]==actor and json.loads(row[1])==change,17)
            continue
        status=prices.publish(con,root,actor,change,int(time.time()),authorize=guard)
    doc=json.loads((root/'public/catalog.json').read_bytes())
    need(doc['revision']==2 and len(doc['items'])==13,18)
    need(all(x['checkoutEnabled'] is False and x['checkoutPath'] is None for x in doc['items']),19)
    known={x['key']:x for x in doc['items'] if x['prices']}
    need(set(known)=={'geo','patent-research'},20)
    for key,fee,usd in [('geo','499.00','69.31'),('patent-research','699.00','97.08')]:
        need(known[key]['prices']==dict(CNY=fee,USD=usd,USDT=usd) and known[key]['aiCostBearer']=='platform',21)
finally:con.close()
PY
