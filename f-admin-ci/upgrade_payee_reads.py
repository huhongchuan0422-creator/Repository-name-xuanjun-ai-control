"""Route authenticated payee reads through the existing F read grant."""

import ast


def upgrade(source):
    tree = ast.parse(source)
    [receiver] = [node for node in tree.body
                  if isinstance(node, ast.FunctionDef) and node.name == 'serve_mall_settings']
    before = ast.get_source_segment(source, receiver)
    after = before
    additions = ", 'mall_payee_options', 'mall_payee_read'"
    for original in ("('mall_customers', 'mall_orders', 'mall_merchants')",
                     "('mall_orders', 'mall_customers', 'mall_merchants')"):
        if after.count(original) != 1:
            raise ValueError('Expected the installed F verified read envelope and branch')
        after = after.replace(original, original[:-1] + additions + ')')

    handler_anchor = "            _send(connection, {'result': handler(binding, grant, params)}, MAX_RESPONSE)"
    if after.count(handler_anchor) != 1:
        raise ValueError('Expected the installed F verified read dispatch')
    handler = (
        "            if operation in ('mall_payee_options', 'mall_payee_read'):\n"
        "                result = binding.settings(grant, operation, params)\n"
        "            else:\n"
        "                result = handler(binding, grant, params)\n"
        "            _send(connection, {'result': result}, MAX_RESPONSE)"
    )
    after = after.replace(handler_anchor, handler)
    # The existing lookup would KeyError before dispatching either settings read.
    lookup = "'mall_merchants': _f_platform_read_merchants}[operation]"
    if after.count(lookup) != 1 or source.count(before) != 1:
        raise ValueError('Existing F list dispatch anchor changed')
    after = after.replace(lookup, "'mall_merchants': _f_platform_read_merchants}.get(operation)")
    updated = source.replace(before, after, 1)
    compile(updated, 'f-payee-read-receiver.py', 'exec')
    return updated
