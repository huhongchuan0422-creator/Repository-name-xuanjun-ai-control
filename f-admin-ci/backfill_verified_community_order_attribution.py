"""Recover only merchant-community attributions supported at order creation."""

import hashlib
import json
import re

from scripts.community_merchant_contract import scope as validate_scope, valid_id
from scripts.community_order_provider_projection import provider_evidence
from scripts.community_order_store import state
from scripts.pr122_customer_core import canonical


def original_affiliation(center, project, identity, key):
    row=center.db.execute(
        'SELECT payload FROM links WHERE channel=? AND subject_idx=? AND project=? AND active=1',
        ('COMMUNITY_MERCHANT_AFFILIATION_V1',key,project),
    ).fetchone()
    if row is None:
        return None
    record=json.loads(center.decrypt(row[0],'merchant-community:'+key))
    community=record.get('community_id')
    if (record.get('scope')!=identity or not isinstance(community,str)
            or not re.fullmatch(r'co_[a-f0-9]{32}',community)):
        raise ValueError('MERCHANT_COMMUNITY_INTEGRITY_CONFLICT')
    return community


def index_key(identity,reference):
    return hashlib.sha256(canonical([identity,reference])).hexdigest()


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


def original_reservations(center, project):
    for key, owner, payload in center.db.execute(
        'SELECT subject_idx,user_id,payload FROM links WHERE channel=? AND project=? AND active=1',
        ('COMMUNITY_ORDER', project),
    ):
        value=json.loads(center.decrypt(payload,'community-order:'+key))
        if not isinstance(value,dict) or set(value)!={'scope','reference','amount_minor'}:
            continue
        identity,reference=value['scope'],value['reference']
        if not isinstance(identity,dict) or not valid_id(reference):
            continue
        validate_scope(identity)
        if center.idx('community-order:'+canonical([identity,reference]).decode())!=key:
            raise ValueError('ORIGINAL_ORDER_BINDING_MISMATCH')
        recorded=list(center.db.execute(
            'SELECT at,seq FROM audit WHERE project=? AND actor=? AND event=? AND object_id=?',
            (project,owner,'COMMUNITY_ORDER_RESERVED',key),
        ))
        if len(recorded)>1:
            raise ValueError('ORIGINAL_ORDER_RESERVATION_TIME_CONFLICT')
        if recorded:
            created,sequence=recorded[0]
            yield identity,reference,owner,dict(value,created_at=created,currency='CNY'),sequence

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
        yield identity,reference,owner,value,None


def candidates(center, order_db, project):
    seen=set()
    for identity,reference,owner,value,reservation_sequence in original_reservations(center,project):
        attribution=index_key(identity,reference)
        if attribution in seen:
            continue
        created = value.get('created_at')
        if type(created) is not int or created <= 0:
            continue
        audit_key=hashlib.sha256(canonical(identity)).hexdigest()
        community=original_affiliation(center,project,identity,audit_key)
        if community is None:
            continue
        if value.get('merchant_community_id',community)!=community:
            raise ValueError('ORIGINAL_ORDER_AFFILIATION_CONFLICT')
        openings=list(center.db.execute(
            'SELECT at,seq FROM audit WHERE project=? AND event=? AND object_id=?',
            (project,'MERCHANT_OPENING_COMMUNITY_RECORDED',audit_key),
        ))
        if len(openings)!=1:
            continue
        opening,opening_sequence=openings[0]
        if (type(opening) is not int or opening <= 0 or opening > created
                or opening == created and (reservation_sequence is None or opening_sequence>=reservation_sequence)):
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
        prior=center.db.execute('SELECT payload,active FROM links WHERE channel=? AND subject_idx=? AND project=?',
                                ('COMMUNITY_ORDER_ATTRIBUTION_V1',attribution,project)).fetchone()
        if prior is not None:
            stored=json.loads(center.decrypt(prior[0],'merchant-order-community:'+attribution))
            if not prior[1] or stored!=dict(scope=identity,reference=reference,merchant_community_id=community):
                raise ValueError('ORIGINAL_ORDER_AFFILIATION_CONFLICT')
            continue
        seen.add(attribution)
        yield identity,reference,owner,community,paid_at


def apply(center, order_db, project, expected_count):
    with center.tx():
        selected=list(candidates(center,order_db,project))
        if len(selected)!=expected_count:
            raise ValueError('COMMUNITY_ORDER_ATTRIBUTION_COUNT_CHANGED')
        for identity,reference,owner,community,_ in selected:
            key=index_key(identity,reference)
            record=dict(scope=identity,reference=reference,merchant_community_id=community)
            center.db.execute('INSERT INTO links VALUES(?,?,?,?,?,1)',
                              ('COMMUNITY_ORDER_ATTRIBUTION_V1',key,owner,project,
                               center.encrypt(canonical(record),'merchant-order-community:'+key)))
        return len(selected)
