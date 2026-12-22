"""Count separately namespaced stores only after the existing native proof check."""

import ast


def repair(source):
    tree = ast.parse(source)
    functions = {node.name: node for node in tree.body if isinstance(node, ast.FunctionDef)}
    targets = ast.get_source_segment(source, functions['_f_platform_read_merchant_targets'])
    totals = ast.get_source_segment(source, functions['_f_platform_read_overview_totals'])
    native_target = "targets[name] = {'scope': scope, 'user_id': owner}"
    native_proof = "opening.get('origin_tenant') != grant['tenant']"
    scope_guard = "if scope['tenant_id'] != grant['tenant']:"
    if (targets.count(native_target) != 1 or targets.count(native_proof) != 1
            or targets.count('verified = read_opened(') != 1 or totals.count(scope_guard) != 1):
        raise ValueError('Installed native store authorization anchors changed')
    if source.count(targets) != 1 or source.count(totals) != 1:
        raise ValueError('Installed overview scopes are ambiguous')

    # The marker stays inside the server. This assignment is reached only
    # after checking the signed opening, origin project/tenant and scope key.
    proven = "targets[name] = {'scope': scope, 'user_id': owner, 'native_origin_verified': True}"
    allowed = ("if (scope['tenant_id'] != grant['tenant'] and "
               "target.get('native_origin_verified') is not True):")
    updated = source.replace(targets, targets.replace(native_target, proven, 1), 1)
    updated = updated.replace(totals, totals.replace(scope_guard, allowed, 1), 1)
    compile(updated, 'f-overview-native-scopes.py', 'exec')
    return updated
