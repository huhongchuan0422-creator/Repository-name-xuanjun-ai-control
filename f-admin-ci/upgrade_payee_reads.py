"""Route authenticated payee reads through the existing F read grant."""

import ast


def _expand_reads(source, base):
    overview = base[:-1] + ", 'mall_overview')"
    matches = [pattern for pattern in (base, overview) if source.count(pattern) == 1]
    if len(matches) != 1:
        raise ValueError('Expected one existing F read allowlist')
    original = matches[0]
    return source.replace(original, original[:-1] + ", 'mall_payee_options', 'mall_payee_read')", 1)


def upgrade_sender(source):
    tree = ast.parse(source)
    [sender] = [node for node in tree.body
                if isinstance(node, ast.FunctionDef) and node.name == 'send_mall_settings']
    [native] = [node for node in tree.body
                if isinstance(node, ast.FunctionDef) and node.name == '_f_send_platform_read']
    if not {'mall_payee_options', 'mall_payee_read'} <= {
            node.value for node in ast.walk(native) if isinstance(node, ast.Constant)
            and isinstance(node.value, str)}:
        raise ValueError('Native authenticated sender does not support payee reads')
    sender_source = ast.get_source_segment(source, sender)
    reads = "('mall_orders', 'mall_customers', 'mall_merchants')"
    if source.count(sender_source) != 1:
        raise ValueError('Existing F sender read allowlist changed')
    updated = source.replace(sender_source, _expand_reads(sender_source, reads), 1)
    compile(updated, 'f-payee-portal-sender.py', 'exec')
    return updated


def upgrade_dispatch(source):
    tree = ast.parse(source)
    [branch] = [node for node in ast.walk(tree) if isinstance(node, ast.If)
                and {'mall_payee_options', 'mall_payee_read', 'mall_payee_save'} <= {
                    item.value for item in ast.walk(node.test) if isinstance(item, ast.Constant)
                    and isinstance(item.value, str)}]
    [call] = [node for node in ast.walk(branch) if isinstance(node, ast.Call)
              and isinstance(node.func, ast.Name) and node.func.id == 'send_mall_settings']
    if len(call.args) != 4 or ast.unparse(call.args[2]) != 'operation':
        raise ValueError('Installed payee dispatch call changed')
    original = ast.get_source_segment(source, call)
    actor = ast.get_source_segment(source, call.args[1])
    if actor == 'authority':
        return source
    if original.count(actor) != 1 or source.count(original) != 1:
        raise ValueError('Installed payee actor selection is ambiguous')
    selected = "(authority if operation in ('mall_payee_options','mall_payee_read') else " + actor + ')'
    updated = source.replace(original, original.replace(actor, selected, 1), 1)
    compile(updated, 'f-payee-portal-dispatch.py', 'exec')
    return updated


def upgrade(source):
    tree = ast.parse(source)
    [receiver] = [node for node in tree.body
                  if isinstance(node, ast.FunctionDef) and node.name == 'serve_mall_settings']
    before = ast.get_source_segment(source, receiver)
    after = before
    for original in ("('mall_customers', 'mall_orders', 'mall_merchants')",
                     "('mall_orders', 'mall_customers', 'mall_merchants')"):
        after = _expand_reads(after, original)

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
    lookups = [tail + '}[operation]' for tail in ("'mall_merchants': _f_platform_read_merchants",
                                                   "'mall_overview': _f_platform_read_overview")]
    matches = [lookup for lookup in lookups if after.count(lookup) == 1]
    if len(matches) != 1 or source.count(before) != 1:
        raise ValueError('Existing F list dispatch anchor changed')
    lookup = matches[0]
    after = after.replace(lookup, lookup.removesuffix('[operation]') + '.get(operation)')
    updated = source.replace(before, after, 1)
    compile(updated, 'f-payee-read-receiver.py', 'exec')
    return updated
