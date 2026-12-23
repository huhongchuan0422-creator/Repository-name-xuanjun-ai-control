"""Attach administration of existing applications without a provider call."""
import ast
import re

OP = 'mall_refund_review'

HANDLER = """

def _f_original_mall_refund_reviewer(actor, grant):
    import json
    import os
    import stat
    from pathlib import Path

    try:
        source = Path(os.environ['F_MALL_SETTINGS_CONFIG'])
        metadata = source.lstat()
        if (not source.is_absolute() or source.resolve() != source or not stat.S_ISREG(metadata.st_mode)
                or metadata.st_uid not in (0, os.geteuid()) or metadata.st_mode & 0o022):
            return False
        original_owners = json.loads(source.read_bytes())['owners']
    except (OSError, ValueError, KeyError, TypeError):
        return False
    return (isinstance(original_owners, dict) and original_owners.get(actor) == 'system_community_platform'
            and grant['role'] == 'PLATFORM_OWNER' and grant['user_id'] == actor)


def _f_review_return_required(refunds, grant, record):
    checker = getattr(refunds, 'platform_return_required', None)
    if callable(checker):
        return checker(grant, record)
    order = refunds.commerce._read(grant['scope'], grant['project'], 'ORDER', record['reference'])
    if not isinstance(order, dict):
        # If the original order cannot be read, approval must not skip return checks.
        return True
    return bool(order.get('mall_payment_binding') and order.get('fulfillment_state') == 'COMPLETED')


def _f_platform_review_refund_application(binding, grant, params):
    from scripts.community_refund_requests import RefundRequests

    refunds = RefundRequests(binding.application.commerce)
    decision = params['decision']
    opinion = params['opinion']
    base = {key: params[key] for key in ('application_id', 'expected_revision')}
    if (not isinstance(opinion, str) or not 1 <= len(opinion.strip()) <= 1000
            or decision not in ('APPROVED', 'REJECTED', 'RETURN_RECEIVED')):
        raise ValueError('INVALID_REFUND_REVIEW_FIELDS')
    if decision == 'RETURN_RECEIVED':
        if not callable(getattr(refunds, 'platform_return_required', None)):
            raise PermissionError('RETURN_REVIEW_NOT_SUPPORTED')
        row = refunds.review(grant, 'mall_return_receive', base)
    else:
        row = refunds.review(grant, 'refund_application_read', {'application_id': base['application_id']})
        if decision == 'APPROVED' and _f_review_return_required(refunds, grant, row):
            if not callable(getattr(refunds, 'platform_return_required', None)):
                raise PermissionError('RETURN_REVIEW_NOT_SUPPORTED')
            row = refunds.review(grant, 'mall_return_approve', dict(base, return_instructions=opinion.strip()))
        else:
            row = refunds.review(grant, 'refund_decide', dict(base, decision=decision, opinion=opinion.strip()))
    return {key: row[key] for key in ('application_id', 'status', 'revision')}

"""


def _extend_collections(source, fn):
    text = ast.get_source_segment(source, fn)
    edits = {}
    for node in ast.walk(ast.parse(text)):
        if not isinstance(node, (ast.Tuple, ast.List, ast.Set)):
            continue
        if not all(isinstance(element, ast.Constant) and isinstance(element.value, str) for element in node.elts):
            continue
        names = tuple(element.value for element in node.elts)
        if not {'mall_orders', 'mall_refunds'} <= set(names):
            continue
        if isinstance(node, ast.Tuple):
            new = repr((*names, OP))
        elif isinstance(node, ast.List):
            new = repr([*names, OP])
        else:
            new = '{' + ', '.join(map(repr, (*names, OP))) + '}'
        edits[ast.get_source_segment(text, node)] = new
    if not edits:
        raise ValueError('ORIGINAL_REFUND_READ_COLLECTION_REQUIRED')
    revised = text
    for old, new in edits.items():
        revised = revised.replace(old, new)
    return source.replace(text, revised, 1)


def update_bridge(source, receiver):
    if OP in source:
        raise ValueError('REFUND_REVIEW_ALREADY_PRESENT')
    methods = {node.name: node for node in ast.parse(source).body if isinstance(node, ast.FunctionDef)}
    source = _extend_collections(source, methods['send_mall_settings'])
    if receiver:
        methods = {node.name: node for node in ast.parse(source).body if isinstance(node, ast.FunctionDef)}
        source = _extend_collections(source, methods['serve_mall_settings'])
        anchor = "'mall_refunds': _f_platform_read_refund_applications"
        guard = """            if operation in ('mall_refunds', 'mall_refund_review'):
                eligible = _f_original_mall_refund_reviewer(actor, grant)
                if operation == 'mall_refund_review' and not eligible:
                    raise PermissionError('ORIGINAL_MALL_REFUND_REVIEWER_REQUIRED')
                grant = dict(grant, refund_review_allowed=eligible)
"""
        first = re.search(r'(?m)^            handler = \{[^\n]+_f_platform_read_refund_applications[^\n]+', source)
        if not first or source.count(anchor) != 1 or '_f_platform_read_grant(binding, actor, {}, portal=portal, read_only=True)' not in source[:first.start()]:
            raise ValueError('ORIGINAL_REFUND_READ_GUARD_REQUIRED')
        source = source[:first.start()] + guard + source[first.start():]
        source = source.replace(anchor, "'mall_refund_review': _f_platform_review_refund_application, " + anchor, 1)
        fields = "fields = ('application_id', 'reference', 'status', 'amount_minor')"
        original_rows = "records = [{key: record[key] for key in fields} for record in page['records']]"
        if source.count(fields)!=1 or source.count(original_rows)!=1:
            raise ValueError('ORIGINAL_REFUND_APPLICATION_FIELDS_REQUIRED')
        source = source.replace(fields, "fields = ('application_id', 'reference', 'status', 'amount_minor', 'revision')", 1)
        source = source.replace(original_rows, """records = [
        dict({key: record[key] for key in fields},
             return_required=_f_review_return_required(refunds, grant, record),
             return_review_available=callable(getattr(refunds, 'platform_return_required', None)),
             review_allowed=grant.get('refund_review_allowed') is True and record.get('user_id') != grant['user_id'])
        for record in page['records']]""", 1)
        source += HANDLER
    source += "\nOPERATIONS.update({'mall_refund_review': {'application_id', 'expected_revision', 'decision', 'opinion'}})\n"
    ast.parse(source)
    return source


def update_portal_dispatch(source):
    fields = re.compile(r"(?m)^(\s*'mall_refunds':\{'after_id'\},)")
    source, count = fields.subn(r"\1\n 'mall_refund_review':{'application_id','expected_revision','decision','opinion'},", source)
    if count != 1:
        raise ValueError('ORIGINAL_PORTAL_REFUND_FIELDS_REQUIRED')
    nodes = [node for node in ast.walk(ast.parse(source))
             if isinstance(node, ast.If) and 'mall_refunds' in ast.unparse(node.test)
             and 'send_mall_settings' in ast.get_source_segment(source, node)]
    node, = nodes
    test = ast.get_source_segment(source, node.test)
    if test.count("'mall_refunds'") != 1 or node.test.lineno != node.test.end_lineno:
        raise ValueError('ORIGINAL_PORTAL_REFUND_DISPATCH_REQUIRED')
    lines = source.splitlines(keepends=True)
    lines[node.test.lineno - 1] = lines[node.test.lineno - 1].replace(test,test.replace("'mall_refunds'", "'mall_refunds', 'mall_refund_review'"),1)
    result = ''.join(lines)
    ast.parse(result)
    return result
