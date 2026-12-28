#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/python3 -IB - <<'PY'
from contextlib import closing
from hashlib import sha256
from pathlib import Path
import sqlite3

root=Path('/usr/local/lib/xuanjun-customer-center')
expected={
    'deploy/pr122-customer-center/ui/management/app.js':'31e10d695db93a28aa3a3eb4f98150e3aaba27bd5f5a18772dcdcfd5332c4e1e',
    'scripts/pr122_customer_ops.py':'37f8475de7738926b36b324b53e79f39f7749ab6909b63e6882ca59c8c5ec353',
}
for name,pin in expected.items():
    path=root/name
    if path.resolve()!=path or not path.is_file() or sha256(path.read_bytes()).hexdigest()!=pin:
        raise SystemExit(61)

database=Path('/var/lib/xuanjun-customer-center/center.sqlite')
if database.resolve()!=database or not database.is_file():
    raise SystemExit(62)
required={
    ('table','corporate_bank_authority_v1'),
    ('trigger','corporate_bank_authority_insert'),
    ('trigger','corporate_bank_authority_update'),
    ('trigger','corporate_bank_binding_attach'),
    ('trigger','corporate_bank_binding_detach'),
    ('trigger','corporate_bank_binding_relink'),
    ('trigger','corporate_bank_binding_member'),
}
with closing(sqlite3.connect(database.as_uri()+'?mode=ro',uri=True,timeout=5)) as conn:
    conn.execute('PRAGMA query_only=ON')
    conn.execute('PRAGMA trusted_schema=OFF')
    conn.set_authorizer(lambda op,a,b,db,source: sqlite3.SQLITE_OK if (
        op==sqlite3.SQLITE_SELECT
        or op==sqlite3.SQLITE_READ and a=='sqlite_master' and source is None
        or op==sqlite3.SQLITE_FUNCTION and b=='lower' and source is None
    ) else sqlite3.SQLITE_DENY)
    args=tuple(name for _,name in sorted(required))
    rows=set(conn.execute(
        'SELECT type,lower(name) FROM sqlite_master WHERE lower(name) IN (?,?,?,?,?,?,?)', args,
    ))
    if rows!=required:
        raise SystemExit(63)
print('CENTER_OWNER_GUARDS_VERIFIED')
PY
