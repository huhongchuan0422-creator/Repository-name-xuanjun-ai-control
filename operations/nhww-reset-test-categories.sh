#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import sqlite3,json,time
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
path=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))/'nc3.db'
categories={'校园服务','专用测试','测1'}
default='校园服务'
now=int(time.time()*1000)
with sqlite3.connect(path.as_uri()+'?mode=rw',uri=True,timeout=10) as db:
 db.execute('BEGIN IMMEDIATE')
 case_data=json.loads(db.execute("SELECT json FROM docs WHERE name='cases'").fetchone()[0])
 config=json.loads(db.execute("SELECT json FROM docs WHERE name='configuration'").fetchone()[0])
 assert isinstance(config['categories'],list) and default in config['categories']
 assert db.execute('SELECT 1 FROM accounts WHERE id=0').fetchone() is None
 records=[item for item in case_data if item.get('category') in categories]
 for item in records:
  key=item['id']
  db.execute('INSERT INTO case_trash(case_id,owner_id,deleted_at,actor_id,item) VALUES(?,?,?,?,?)',(key,item.get('ownerId'),now,0,json.dumps(item,ensure_ascii=False)))
  db.execute("UPDATE case_notices SET state='superseded' WHERE case_id=? AND state IN ('pending','waiting-template')",(key,))
  db.execute("INSERT INTO audit(ts,account_id,action,detail) VALUES(?,NULL,'case_archive',?)",(now,key))
 survivors=[item for item in case_data if item.get('category') not in categories]
 if records:
  db.execute("UPDATE docs SET version=version+1,json=?,updated_at=? WHERE name='cases'",(json.dumps(survivors,ensure_ascii=False),now))
 before=json.dumps(config,ensure_ascii=False)
 config['categories']=[category for category in config['categories'] if category not in categories or category==default]
 for field in ('flows','active'):
  for category in categories:
   config[field].pop(category,None)
 after=json.dumps(config,ensure_ascii=False)
 if before!=after:
  db.execute("UPDATE docs SET version=version+1,json=?,updated_at=? WHERE name='configuration'",(after,now))
  db.execute("INSERT INTO audit(ts,account_id,action,detail) VALUES(?,NULL,'test_category_reset',?)",(now,'Campus test reset requested by workspace owner'))
 assert json.loads(db.execute("SELECT json FROM docs WHERE name='configuration'").fetchone()[0])==config
 assert all(db.execute('SELECT 1 FROM case_trash WHERE case_id=?',(item['id'],)).fetchone() for item in records)
 print('NHWW_TEST_RESET_OK',len(records))
PY
