#!/bin/bash
set -euo pipefail
umask 077
runuser -u xuanjun-customer -- /usr/local/lib/xuanjun-customer-runtime/venv/bin/python -IB - <<'PY'
import sqlite3,sys,json
from pathlib import Path
from contextlib import contextmanager
root=Path('/usr/local/lib/xuanjun-customer-center')
sys.path.insert(0,str(root))
from scripts import quota_pool as q,admin_step
def check(x,n):
 if not x:raise SystemExit(n)
js=(root/'deploy/pr122-customer-center/ui/management/app.js').read_text()
html=(root/'deploy/pr122-customer-center/ui/management/index.html').read_text()
check('name="threshold"' in html and 'threshold' in js and 'pool_rules' in js and 'pool_rules' in admin_step.WRITES,31)
class Fixture:
 db=sqlite3.connect(':memory:',isolation_level=None)
 def now(self):return 1800000000
 def projects(self,u):return []
 def audit(self,*a):pass
 @contextmanager
 def tx(self):
  with self.db:
   self.db.execute('BEGIN IMMEDIATE')
   yield
c=Fixture()
db=c.db
db.row_factory=sqlite3.Row
db.executescript("""CREATE TABLE accounts(id,verified);INSERT INTO accounts VALUES('qa',1);
 CREATE TABLE settings(k,v);INSERT INTO settings VALUES('enterprise_manager_v1','qa');
 CREATE TABLE enterprise_orgs(id,name);INSERT INTO enterprise_orgs VALUES('test','test');""")
db.execute("INSERT INTO settings VALUES('shop_manager_v1',?)",(json.dumps(dict(version=1,user_id='qa',active=True,permissions=['catalog.price','gifts.manage'])),))
q.install(db)
a,b='1'*24,'2'*24
def observe(account,value):
 q.observe(c,account,1,available=True,expires=c.now()+200,windows=[dict(remaining=value,reset=c.now()+1000)])
with c.tx():
 for index,account in enumerate((a,b)):
  data=dict(kind='subscription',vendor='OpenAI',alias='QA'+str(index),plan='QA',models=['test'],priority=index+1,enabled=True,remaining=None,resets=0,balance=None,currency='CNY',validUntil=0)
  db.execute('INSERT INTO model_pool VALUES(?,?,NULL,1)',(account,json.dumps(data)))
  observe(account,15 if not index else 82)
def read():
 return next(x for x in q.manage(c,'qa',dict(action='pool_read'),lambda:'qa')['projects'] if x['id']=='org/test')['rule']
r=read()
check(r.pop('revision')==0 and r['threshold']==15,32)
r.update(auto=True,accounts=[a,b],models=['test'],slots=[[a,'test'],[b,'test'],None])
def save(rev):
 q.manage(c,'qa',dict(action='pool_rules',projects={'org/test':rev},rule=r),lambda:'qa')
save(0)
check(read()['threshold']==15,33)
def pick(ref):
 return q.reserve(c,'org/test',ref,{(a,'test'),(b,'test')})[0]
with c.tx():
 check(pick('one')==a,34)
 observe(a,14.99)
 check(pick('two')==b and pick('one')==a,35)
r['threshold']=10
save(1)
check(read()['threshold']==10,36)
with c.tx():check(pick('three')==a,37)
from scripts.pr122_customer_core import Conflict
with c.tx():
 try:
  q.observe(c,a,0,available=True,expires=c.now()+200,windows=[dict(remaining=1,reset=c.now()+1000)])
 except Conflict:
  pass
 else:
  check(False,38)
 check(pick('four')==a,39)
print('ENTERPRISE_QUOTA_RULES_PASS')
db.close()
PY