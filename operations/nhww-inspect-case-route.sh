#!/usr/bin/env bash
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import sqlite3,json
env=dict(line.split('=',1) for line in Path('/etc/nhww/nhww.env').read_text().splitlines() if line.startswith('NC_DATA_DIR='))
path=Path(env['NC_DATA_DIR'].strip().strip(chr(34)).strip(chr(39)))/'nc3.db'
with sqlite3.connect(path.as_uri()+'?mode=ro',uri=True) as db:
 rows=json.loads(db.execute("SELECT json FROM docs WHERE name='cases'").fetchone()[0])
 case=next(c for c in rows if c['id']=='NC-20261212-008')
 flow=case.get('flowSnapshot') or {}
 nodes=flow.get('nodes',[])
 index=case.get('flowCursor')
 node=nodes[index] if isinstance(index,int) and 0<=index<len(nodes) else {}
 dest=(node.get('replyRoutes',{}).get('transfer') or {}).get('next',node.get('next'))
 nxt=nodes[dest] if isinstance(dest,int) and 0<=dest<len(nodes) else {}
 roster=[case.get('handoverPeople',{}).get(name.split('·')[0].strip(),name.split('·')[0].strip()) for name in nxt.get('people',[])]
 active=sum(bool(db.execute('SELECT 1 FROM accounts WHERE name=? AND person>=0 AND active=1',(name,)).fetchone()) for name in roster)
 print('NHWW_ROUTE',json.dumps(dict(version=flow.get('number'),serial=flow.get('serial'),cursor=index,next=dest,nextType=nxt.get('type'),configured=len(roster),active=active),ensure_ascii=True))
PY
