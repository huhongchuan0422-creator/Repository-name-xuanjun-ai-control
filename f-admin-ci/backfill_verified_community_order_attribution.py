"""Recover only merchant-community attributions supported at order creation."""

import hashlib
import json

from scripts.community_merchant_affiliation import merchant_affiliation, order_affiliation, record_order_affiliation
from scripts.community_merchant_contract import scope as validate_scope, valid_id
from scripts.community_order_provider_projection import provider_evidence
from scripts.community_order_store import state
from scripts.pr122_customer_core import canonical


def signed_payment_time(db, identity, reference, order):
    evidence = provider_evidence(db, identity, reference)
    if evidence is None:
        return None
    times = set()
    for raw, in db.execute(
        'SELECT evidence_source FROM order_events WHERE tenant_id=? AND merchant_id=? AND store_id=? AND reference=?',
        (*validate_scope(identity), reference),
    ):
        try:
            event = json.loads(raw)
        except (ValueError, TypeError):
            continue
        if (isinstance(event, dict) and event.get('source') == 'WECHAT_SIGNED_PAYMENT_TIME'
                and event.get('transaction_id') == evidence['transaction_id']):
            ts = event.get('paid_at')
            if type(ts) is not int or ts <= 0:
                raise ValueError('COMMUNITY_ORDER_PAYMENT_TIME_CONFLICT')
            times.add(ts)
    if len(times) > 1:
        raise ValueError('COMMUNITY_ORDER_PAYMENT_TIME_CONFLICT')
    return next(iter(times), None)


def candidates(center, order_db, project):
    for key, owner, payload in center.db.execute(
        'SELECT subject_idx,user_id,payload FROM links WHERE channel=? AND project=? AND active=1',
        ('COMMUNITY_COMMERCE_V1', project),
    ):
        value = json.loads(center.decrypt(payload, 'community-commerce:'+key))
        if not isinstance(value, dict) or not isinstance(value.get('lines'), list):
            continue
        identity, reference = value.get('scope'), value.get('reference')
        if not isinstance(identity, dict) or not valid_id(reference):
            continue
        validate_scope(identity)
        if hashlib.sha256(canonical([identity,'ORDER',reference])).hexdigest()!=key or value.get('user_id')!=owner:
            continue
        created = value.get('created_at')
        if type(created) is not int or created <= 0:
            continue
        affiliation = merchant_affiliation(center,project,identity)
        if affiliation is None:
            continue
        community = affiliation['community_id']
        if value.get('merchant_community_id',community)!=community:
            raise ValueError('ORIGINAL_ORDER_AFFILIATION_CONFLICT')
        audit_key=hashlib.sha256(canonical(identity)).hexdigest()
        opening=center.db.execute(
            'SELECT MIN(at) FROM audit WHERE project=? AND event=? AND object_id=?',
            (project,'MERCHANT_OPENING_COMMUNITY_RECORDED',audit_key),
        ).fetchone()[0]
        if type(opening) is not int or opening <= 0 or opening > created:
            continue
        try:
            order=state(order_db,identity,reference)
        except ValueError:
            continue
        if (order['state'] not in ('SUCCESS','REFUNDED') or order['amount_minor']!=value.get('amount_minor')
                or order['currency']!=value.get('currency')):
            continue
        paid_at=signed_payment_time(order_db,identity,reference,order)
        if paid_at is None or paid_at < created:
            continue
        prior=order_affiliation(center,project,identity,reference)
        if prior is not None:
            if prior!=community:
                raise ValueError('ORIGINAL_ORDER_AFFILIATION_CONFLICT')
            continue
        yield identity,reference,owner,community,paid_at


def apply(center, order_db, project, expected_count):
    with center.tx():
        selected=list(candidates(center,order_db,project))
        if len(selected)!=expected_count:
            raise ValueError('COMMUNITY_ORDER_ATTRIBUTION_COUNT_CHANGED')
        for identity,reference,owner,community,_ in selected:
            if record_order_affiliation(center,project,identity,reference,owner)!=community:
                raise ValueError('ORIGINAL_ORDER_AFFILIATION_CONFLICT')
        return len(selected)
