"""Add only the existing refund application directory to verified portal reads."""
import ast
import re

OP = 'mall_refunds'
READERS = frozenset(('mall_orders', 'mall_customers', 'mall_merchants', 'mall_overview'))
REFUND_READ = """

def _f_platform_read_refund_applications(binding, grant, params):
    from scripts.community_refund_requests import RefundRequests

    refunds = RefundRequests(binding.application.commerce)
    page = refunds.directory(grant, params)
    fields = ('application_id', 'reference', 'status', 'amount_minor')
    records = [{key: record[key] for key in fields} for record in page['records']]
    return dict(records=records, has_more=page['has_more'], next_cursor=page['next_cursor'])


"""


def _add_read_tuples(source, function):
    block = ast.get_source_segment(source, function)
    tree = ast.parse(block)
    anchors = []
    for node in ast.walk(tree):
        if not isinstance(node, (ast.Tuple, ast.Set, ast.List)):
            continue
        if not all(isinstance(item, ast.Constant) and isinstance(item.value, str) for item in node.elts):
            continue
        names = tuple(item.value for item in node.elts)
        if 'mall_orders' not in names or not set(names) & {'mall_customers', 'mall_merchants', 'mall_overview'}:
            continue
        old = ast.get_source_segment(block, node)
        if isinstance(node, ast.Tuple):
            updated = repr((*names, OP))
        elif isinstance(node, ast.List):
            updated = repr([*names, OP])
        else:
            updated = '{' + ', '.join(map(repr, (*names, OP))) + '}'
        anchors.append((old, updated))
    if not anchors:
        raise ValueError('MISSING_SCOPED_F_READ_TUPLE')
    updated = block
    for old, replacement in dict(anchors).items():
        updated = updated.replace(old, replacement)
    return source.replace(block, updated, 1)


def update_bridge(source, receiver):
    tree = ast.parse(source)
    methods = {node.name: node for node in tree.body if isinstance(node, ast.FunctionDef)}
    if '_f_send_platform_read' not in methods or OP in source:
        raise ValueError('UNEXPECTED_F_REFUND_BRIDGE_SOURCE')
    source = _add_read_tuples(source, methods['send_mall_settings'])
    if receiver:
        tree = ast.parse(source)
        serve, = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == 'serve_mall_settings']
        block = ast.get_source_segment(source, serve)
        if not all(name in block for name in ('_f_platform_read_grant', 'read_only=True', '_f_platform_read_orders')):
            raise ValueError('MISSING_VERIFIED_F_RECEIVER')
        source = _add_read_tuples(source, serve)
        anchor = "'mall_orders': _f_platform_read_orders"
        if source.count(anchor) != 1:
            raise ValueError('MISSING_EXACT_F_READ_DISPATCH')
        source = source.replace(anchor, "'mall_refunds': _f_platform_read_refund_applications, " + anchor, 1)
        source += REFUND_READ
    source += "\nOPERATIONS.update({'mall_refunds': {'after_id'}})\n"
    ast.parse(source)
    return source


def update_portal_dispatch(source):
    if "'mall_refunds':" in source and "'mall_refunds'" in source:
        return source
    fields = re.compile(r"(?m)^(\s*'mall_orders':\s*\{[^{}]+\},)")
    source, changes = fields.subn(r"\1\n 'mall_refunds':{'after_id'},", source)
    if changes != 1:
        raise ValueError('MISSING_PORTAL_READ_FIELDS')
    tree = ast.parse(source)
    target, = [node for node in ast.walk(tree)
               if isinstance(node, ast.If) and isinstance(node.test, ast.Compare)
               and 'mall_orders' in ast.unparse(node.test)
               and 'send_mall_settings' in ast.get_source_segment(source, node)]
    expr = ast.get_source_segment(source, target.test)
    if expr.count("'mall_orders'") != 1:
        raise ValueError('MISSING_PORTAL_READ_DISPATCH')
    rows = source.splitlines(keepends=True)
    if target.test.lineno != target.test.end_lineno:
        raise ValueError('UNEXPECTED_PORTAL_READ_DISPATCH')
    rows[target.test.lineno - 1] = rows[target.test.lineno - 1].replace(
        expr, expr.replace("'mall_orders'", "'mall_orders', 'mall_refunds'"), 1)
    result = ''.join(rows)
    ast.parse(result)
    return result
