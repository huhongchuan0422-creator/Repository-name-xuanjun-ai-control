"""Add the mall settings actions to the existing portal admin dispatcher."""

from pathlib import Path
import sys


def integrate(source, *, socket_path=None):
    fields = 'FIELDS={\n'
    root_guard = " if authority['kind']!='ROOT':raise Denied('ROOT_ADMIN_MANAGEMENT_REQUIRED')\n"
    if source.count(fields) != 1 or source.count(root_guard) != 1:
        raise ValueError('Original platform admin dispatch anchors changed')
    refund_fields = """ 'mall_refunds':{'after_id'},
 'mall_refund_approve':{'application_id','expected_revision'},
 'mall_refund_query':{'application_id'},
 'mall_refund_reject':{'application_id','expected_revision','opinion'},
 'mall_return_approve':{'application_id','expected_revision','return_instructions'},
 'mall_return_receive':{'application_id','expected_revision'},
"""
    if any(name in source for name in ('mall_refunds', 'mall_refund_approve', 'mall_refund_query')):
        raise ValueError('Refund operations already exist in the platform dispatcher')
    payee_branch = " if operation in ('mall_payee_options','mall_payee_read','mall_payee_save'):"
    refund_branch = """ if operation in ('mall_refunds','mall_refund_approve','mall_refund_query','mall_return_approve','mall_return_receive','mall_refund_reject'):
  import os
  from scripts.community_mall_settings_bridge import send_mall_settings
  path=os.environ.get('COMMUNITY_MALL_SETTINGS_SOCKET','')
  if not path.startswith('/'):raise Denied('PLATFORM_MALL_SETTINGS_UNAVAILABLE')
  if authority['uid']!=uid:raise Denied('PLATFORM_ADMIN_SESSION_CHANGED')
  try:
   return send_mall_settings(path,authority,operation,params,scene='f-love-mall')
  except PermissionError as error:
   raise Denied(str(error)) from error
"""
    if socket_path is not None:
        if not isinstance(socket_path, str) or not Path(socket_path).is_absolute() or '..' in Path(socket_path).parts:
            raise ValueError('Invalid installed portal socket')
        refund_branch = refund_branch.replace(
            "path=os.environ.get('COMMUNITY_MALL_SETTINGS_SOCKET','')",
            "path=" + repr(socket_path), 1)
    source = source.replace(root_guard, root_guard + refund_branch, 1)
    if 'mall_payee_options' in source:
        if source.count(payee_branch) != 1 or source.index(payee_branch) < source.index(root_guard):
            raise ValueError('Installed mall settings dispatch anchor changed')
        return source.replace(fields, fields + refund_fields, 1)
    source = source.replace(fields, fields + refund_fields + """ 'mall_payee_options':set(),
 'mall_payee_read':{'scene'},
 'mall_payee_save':{'scene','expected_revision','merchant_locator','sub_mchid','payee_name'},
""", 1)
    return source.replace(root_guard, root_guard + payee_branch + """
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
