"""Advertise two previously authorized reads through the original session catalog."""
import ast
import re


def upgrade(source):
    pattern = r"""and\s+set\(template\.get\((['"])operations\1,\s*(?:\(\)|\[\])\)\)\s*==\s*set\(ops\)"""
    replacements = tuple(re.finditer(pattern, source))
    if len(replacements) != 1:
        raise ValueError('EXACT_COMMUNITY_SESSION_CATALOG_REQUIRED')
    match, = replacements
    before = source[:match.start()]
    after = source[match.end():]
    if not all(name in before for name in ('platform_community_directory', 'platform_community_finance')):
        raise ValueError('EXACT_COMMUNITY_SESSION_SCOPE_REQUIRED')
    replacement = (
        "and set(template.get('operations', ())) in (set(ops), set(ops) | "
        "{'platform_community_directory': {'members'}, "
        "'platform_community_finance': {'community_refunds'}}.get(name, set()))"
    )
    result = before + replacement + after
    ast.parse(result)
    return result
