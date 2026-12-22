"""Admit the verified read envelope before the legacy request gate."""
import ast

READS = frozenset(('mall_customers', 'mall_orders', 'mall_merchants'))
BASE = frozenset(('actor', 'operation', 'params'))
CONDITION = (
    "set(request) != ({'actor', 'operation', 'params', 'portal'} "
    "if request.get('operation') in ('mall_customers', 'mall_orders', 'mall_merchants') "
    "else {'actor', 'operation', 'params'})"
)


def fix(source):
    tree = ast.parse(source)
    [receiver] = [node for node in tree.body
                  if isinstance(node, ast.FunctionDef) and node.name == 'serve_mall_settings']
    named_handlers = {node.id for node in ast.walk(receiver) if isinstance(node, ast.Name)}
    if not {'_f_platform_read_grant', '_f_platform_read_customers',
            '_f_platform_read_orders', '_f_platform_read_merchants'} <= named_handlers:
        raise ValueError('MISSING_VERIFIED_PLATFORM_READ_HANDLERS')
    gates = []
    for node in ast.walk(receiver):
        if not isinstance(node, ast.If) or not isinstance(node.test, ast.Compare):
            continue
        cond = node.test
        if (ast.unparse(cond.left) == 'set(request)' and len(cond.ops) == 1
                and isinstance(cond.ops[0], ast.NotEq)
                and isinstance(cond.comparators[0], ast.Set)):
            tags = frozenset(x.value for x in cond.comparators[0].elts if isinstance(x, ast.Constant))
            if tags == BASE:
                gates.append(node)
    [gate] = gates
    if not any(isinstance(node, ast.If) and node.lineno > gate.lineno
               and 'portal' in ast.unparse(node.test)
               and 'set(request)' in ast.unparse(node.test)
               for node in ast.walk(receiver)):
        raise ValueError('MISSING_EXACT_PORTAL_AUTHORITY_CHECK')
    lines = source.splitlines(keepends=True)
    line = lines[gate.lineno-1]
    if line.strip().endswith(':') and gate.lineno == gate.test.end_lineno:
        lines[gate.lineno-1] = ' ' * gate.col_offset + 'if ' + CONDITION + ':\n'
    else:
        raise ValueError('UNSUPPORTED_LEGACY_GATE_LAYOUT')
    patched = ''.join(lines)
    compile(patched, 'native-f-read-bridge.py', 'exec')
    return patched
