"""Install only the F platform read operations into the existing mall bridge."""

import ast


_READERS = {
    '_matches_portal_realm': '_f_platform_read_realm',
    'resolve_mall_grant': '_f_platform_read_grant',
    '_mall_customers': '_f_platform_read_customers',
    '_mall_orders': '_f_platform_read_orders',
    '_mall_merchants': '_f_platform_read_merchants',
    'send_mall_settings': '_f_send_platform_read',
}
_OPERATIONS = ('mall_orders', 'mall_customers', 'mall_merchants')


class _IsolateReadNames(ast.NodeTransformer):
    def visit_FunctionDef(self, node):
        node.name = _READERS.get(node.name, node.name)
        return self.generic_visit(node)

    def visit_Name(self, node):
        node.id = _READERS.get(node.id, node.id)
        return node


def _function(tree, name):
    matches = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == name]
    if len(matches) != 1:
        raise ValueError('Expected exactly one function: ' + name)
    return matches[0]


def assemble(source, public):
    """Graft the two reads while retaining all established write handlers."""
    original = ast.parse(source)
    candidate = ast.parse(public)
    if any(isinstance(node, ast.FunctionDef) and node.name in _READERS.values()
           for node in original.body):
        raise ValueError('Platform read operations already integrated')
    sender = _function(original, 'send_mall_settings')
    receiver = _function(original, 'serve_mall_settings')
    sender_body = sender.body[1:] if ast.get_docstring(sender) else sender.body
    prefix = '        _validate_operation(operation, params, scene)'
    lines = source.splitlines(keepends=True)
    receiver_lines = lines[receiver.lineno - 1:receiver.end_lineno]
    anchors = [index for index, line in enumerate(receiver_lines) if line.rstrip() == prefix]
    if len(anchors) != 1:
        raise ValueError('Original receiver validation anchor changed')
    preceding = ''.join(receiver_lines[:anchors[0]])
    peer = preceding.find('if uid != portal_uid:')
    request = preceding.find('request = _read(connection, MAX_REQUEST)')
    if not 0 <= peer < request:
        raise ValueError('Receiver must verify Unix peer before reading the request')
    branches = [
        (receiver.lineno - 1 + anchors[0], [
            "        if operation in ('mall_orders', 'mall_customers', 'mall_merchants'):\n",
            "            _validate_operation(operation, params, scene)\n",
            "            portal = request.get('portal')\n",
            "            if type(portal) is not dict or set(request) != {'actor','operation','params','portal'}:\n",
            "                raise PermissionError('PLATFORM_MALL_SETTINGS_ACTOR_DENIED')\n",
            "            grant = _f_platform_read_grant(binding, actor, {}, portal=portal, read_only=True)\n",
            "            if grant is None or grant.get('role') != 'PLATFORM_OWNER':\n",
            "                raise PermissionError('PLATFORM_MALL_SETTINGS_ACTOR_DENIED')\n",
            "            handler = {'mall_orders': _f_platform_read_orders, 'mall_customers': _f_platform_read_customers, 'mall_merchants': _f_platform_read_merchants}[operation]\n",
            "            _send(connection, {'result': handler(binding, grant, params)}, MAX_RESPONSE)\n",
            "            return\n",
        ]),
        (sender_body[0].lineno - 1, [
            "    if operation in ('mall_orders', 'mall_customers', 'mall_merchants'):\n",
            "        return _f_send_platform_read(path, root_account, operation, params, scene=scene)\n",
        ]),
    ]
    for index, block in sorted(branches, reverse=True):
        lines[index:index] = block
    helper = _IsolateReadNames()
    additions = [
        'OPERATIONS.update({\n'
        "    'mall_orders': {'after_id', 'status'},\n"
        "    'mall_customers': {'after_id'},\n"
        "    'mall_merchants': {'after_workspace'},\n"
        '})',
        *(ast.unparse(helper.visit(_function(candidate, name))) for name in _READERS),
    ]
    result = ''.join(lines).rstrip() + '\n\n\n' + '\n\n\n'.join(additions) + '\n'
    completed = ast.parse(result)
    for method in original.body:
        if isinstance(method, ast.FunctionDef) and method.name not in ('send_mall_settings', 'serve_mall_settings'):
            if ast.dump(_function(completed, method.name)) != ast.dump(method):
                raise ValueError('Existing operation changed: ' + method.name)
    return result

