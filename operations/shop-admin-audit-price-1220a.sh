#!/bin/bash
set -eu
/usr/bin/python3 -IB - <<'PY'
import sqlite3,os,json,pwd
u=pwd.getpwnam('xuanjun-customer')
assert u.pw_uid==986
os.setgroups([]);os.setgid(u.pw_gid);os.setuid(986)
db=sqlite3.connect('file:/var/lib/xuanjun-customer-center/center.sqlite?mode=ro',uri=True)
db.execute('pragma query_only=on')
db.execute('begin')
approved=[dict(action='price',revision=0,key='geo',billingMode='monthly',listed=True,cny='499.00',fx='7.20'),
          dict(action='price',revision=1,key='patent-research',billingMode='usage',listed=True,cny='699.00',fx='7.20')]
for change in approved:
 row=db.execute('SELECT actor,event FROM shop_price_history WHERE revision=?',(change['revision']+1,)).fetchone()
 assert row and row[0]=='authorized-product-price-1220' and json.loads(row[1])==change
print('PRICE_SEED_VERIFIED')
PY
