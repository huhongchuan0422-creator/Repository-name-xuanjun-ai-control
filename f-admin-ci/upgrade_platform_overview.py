"""Install the overview alongside the three verified reads on an active bridge."""

import ast


_READS = "('mall_orders', 'mall_customers', 'mall_merchants')"
_ENVELOPE_READS = "('mall_customers', 'mall_orders', 'mall_merchants')"


def _once(source, before, after):
    if source.count(before) != 1:
        raise ValueError('F overview upgrade anchor changed: ' + before)
    return source.replace(before, after, 1)


def upgrade_receiver(source, candidate):
    """Extend only read allowlists and factor the established merchant target reader."""
    if 'mall_overview' in source:
        raise ValueError('F overview operation already installed')
    if source.count(_READS) != 3 or source.count(_ENVELOPE_READS) != 1:
        raise ValueError('F receiver does not have the verified sender and envelope gates')
    for reads in (_READS, _ENVELOPE_READS):
        source = source.replace(reads, reads[:-1] + ", 'mall_overview')")
    source = _once(source, "'mall_merchants': _f_platform_read_merchants}",
                   "'mall_merchants': _f_platform_read_merchants, 'mall_overview': _f_platform_read_overview}")

    tree = ast.parse(source)
    [merchant] = [node for node in tree.body if getattr(node, 'name', None) == '_f_platform_read_merchants']
    installed = ast.get_source_segment(source, merchant)
    [targets_line] = [line for line in installed.splitlines()
                      if line.strip().startswith('targets.update(merchants._native_targets(')]
    prefix, suffix = installed.split(targets_line, 1)
    cursor_start, guard_start = prefix.index("    cursor = params["), prefix.index("    if grant['scope']")
    cursor_checks = prefix[cursor_start:guard_start]
    targets = (prefix[:cursor_start] + prefix[guard_start:] + targets_line).replace(
        'def _f_platform_read_merchants(binding, grant, params):',
        'def _f_platform_read_merchant_targets(binding, grant):', 1,
    ) + '\n    return merchants, targets, unavailable'
    replacement = targets + '\n\n\ndef _f_platform_read_merchants(binding, grant, params):\n' + cursor_checks
    replacement += '    app = binding.application\n'
    replacement += '    merchants, targets, unavailable = _f_platform_read_merchant_targets(binding, grant)' + suffix
    source = _once(source, installed, replacement)
    [totals] = [node for node in ast.parse(candidate).body
                if isinstance(node, ast.FunctionDef) and node.name == 'platform_overview']
    totals.name = '_f_platform_read_overview_totals'
    source += "\n\nOPERATIONS['mall_overview'] = set()\n\n" + ast.unparse(totals) + '\n\n'
    source += (
        'def _f_platform_read_overview(binding, grant, params):\n'
        '    _, targets, unavailable = _f_platform_read_merchant_targets(binding, grant)\n'
        '    return _f_platform_read_overview_totals(binding, grant, targets, unavailable)\n'
    )
    compile(source, 'f-overview-native-bridge.py', 'exec')
    return source


def upgrade_portal_dispatch(source):
    fields = " 'mall_merchants':{'after_workspace'},\n"
    source = _once(source, fields, fields + " 'mall_overview':set(),\n")
    reads = "('mall_orders','mall_customers','mall_merchants')"
    source = _once(source, reads, reads[:-1] + ",'mall_overview')")
    compile(source, 'f-overview-portal-dispatch.py', 'exec')
    return source


def upgrade_sender(source):
    if 'mall_overview' in source:
        raise ValueError('F overview operation already installed')
    tree = ast.parse(source)
    for name in ('send_mall_settings', '_f_send_platform_read'):
        [node] = [node for node in tree.body if getattr(node, 'name', None) == name]
        original = ast.get_source_segment(source, node)
        replacement = _once(original, _READS, _READS[:-1] + ", 'mall_overview')")
        source = _once(source, original, replacement)
    source += "\n\nOPERATIONS['mall_overview'] = set()\n"
    compile(source, 'f-overview-portal-sender.py', 'exec')
    return source
