#!/bin/bash
set -euo pipefail
umask 077
/usr/bin/systemctl is-active --quiet xuanjun-customer-center.service
/usr/bin/python3 -IB - <<'PY'
"""Read-only readiness of existing Center sources. No customer rows or credentials returned."""
from pathlib import Path
import os,stat,sqlite3,json,sys
def check(path):
 p=Path(path)
 if not p.is_file() or p.resolve()!=p:raise SystemExit(6)
 return p
etc=Path('/etc/xuanjun-customer-center')
root=Path('/var/lib/xuanjun-customer-center')
src=Path('/usr/local/lib/xuanjun-customer-center/scripts')
cfg=json.loads(check(etc/'runtime.json').read_bytes())
ops=check(src/'pr122_customer_ops.py').read_text()
http=check(src/'pr122_customer_http.py').read_text()
profile=cfg.get('deployment_profile')
if profile!='ACCOUNT_GEO_TRIAL_V1':raise SystemExit(7)
center=check(root/'center.sqlite')
with sqlite3.connect(center.as_uri()+'?mode=ro',uri=True,timeout=4) as db:
 db.execute('PRAGMA query_only=ON')
 tables={r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
if not {'projects','members','links','accounts','shop_price_history','center_stored_entries'}<=tables:raise SystemExit(8)
def configured(fields):
 return any(cfg.get(k) for k in fields) or any(isinstance(cfg.get('providers'),dict) and cfg['providers'].get(k) for k in fields)
registration=bool(configured(('saas_provider_config','saas_grants','saas_factory','workspace_sources','saas_runtime_config','saas_contracts','community_grants')))
source=bool('saas_factory' in ops or 'workspace_sources' in ops or 'configure_bundle_checkout' in ops or 'saas_provider_config' in http)
stores=bool({'module_prices','module_entitlements','saas_offer_versions','saas_order_preparations'}<=tables or configured(('saas_database','saas_database_root','saas_storage','saas_stores','saas_runtime','saas_runtime_config','saas_provider_config')))
finance=bool(configured(('finance_authority','saas_finance','saas_checkout','saas_reversal','saas_finance_config','saas_provider_config','saas_settlement_operator')))
cost=bool('component_costs' in tables or configured(('saas_costs','saas_cost_source','saas_provider_config')))
ready=[registration,source,stores,finance,cost]
print(dict(registered=registration,source=source,stores=stores,finance=finance,cost=cost))
# 32..63 mean unready; the lower bits are presence flags only, in the order above.
if not all(ready):raise SystemExit(32+sum(1<<i for i,ok in enumerate(ready) if ok))
PY
