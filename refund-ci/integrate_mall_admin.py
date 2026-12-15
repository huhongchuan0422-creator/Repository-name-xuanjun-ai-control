"""Add the mall settings actions to the existing portal admin dispatcher."""

from pathlib import Path
import sys


def integrate(source):
    fields = 'FIELDS={\n'
    root_guard = " if authority['kind']!='ROOT':raise Denied('ROOT_ADMIN_MANAGEMENT_REQUIRED')\n"
    if source.count(fields) != 1 or source.count(root_guard) != 1:
        raise ValueError('Original platform admin dispatch anchors changed')
    source = source.replace(fields, fields + """ 'mall_refunds':{'after_id'},
 'mall_refund_approve':{'application_id','expected_revision'},
 'mall_refund_query':{'application_id'},
 'mall_payee_options':set(),
 'mall_payee_read':{'scene'},
 'mall_payee_save':{'scene','expected_revision','merchant_locator','sub_mchid','payee_name'},
""", 1)
    return source.replace(root_guard, root_guard + """ if operation in ('mall_payee_options','mall_payee_read','mall_payee_save','mall_refunds','mall_refund_approve','mall_refund_query'):
  import os
  from scripts.community_mall_settings_bridge import send_mall_settings
  path=os.environ.get('COMMUNITY_MALL_SETTINGS_SOCKET','')
  if not path.startswith('/'):raise Denied('PLATFORM_MALL_SETTINGS_UNAVAILABLE')
  try:
   return send_mall_settings(path,{'kind':authority['kind'],'user_id':uid},operation,params,scene='f-love-mall')
  except PermissionError as error:
   raise Denied(str(error)) from error
  except ValueError as error:
   if str(error)=='MALL_PAYEE_SETTINGS_VERSION_CONFLICT':raise Conflict(str(error)) from error
   raise
""", 1)


if __name__ == '__main__':
    original, output = map(Path, sys.argv[1:])
    candidate = integrate(original.read_text(encoding='utf-8'))
    compile(candidate, str(output), 'exec')
    with output.open('x', encoding='utf-8') as target:
        target.write(candidate)
