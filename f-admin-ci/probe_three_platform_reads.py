"""Probe one isolated F receiver against its protected production snapshot."""
import json
import runpy
import sys

bridge = runpy.run_path(sys.argv[1])
project, tenant = json.loads(sys.argv[3])
actor = dict(uid='fixture-isolated-f-reader', kind='ROOT', project=project, tenant=tenant, revision=1)
send = bridge['send_mall_settings']

for operation, params in (
    ('mall_orders', {'after_id': 0, 'status': 'ALL'}),
    ('mall_customers', {'after_id': ''}),
    ('mall_merchants', {'after_workspace': ''}),
):
    result = send(sys.argv[2], actor, operation, params, scene='f-love-mall')
    if not result['records']:
        raise RuntimeError('AUTHORIZED_SOURCE_EMPTY')

try:
    send(sys.argv[2], dict(actor, tenant='outside-fixture'),
         'mall_merchants', {'after_workspace': ''}, scene='f-love-mall')
except PermissionError:
    pass
else:
    raise AssertionError('FOREIGN_REALM_ACCEPTED')
