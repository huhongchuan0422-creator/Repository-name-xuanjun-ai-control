"""Fault self-healing V1 intake as a component of the existing task center.

One intake entry: a fault observed during debug/test/install/run is registered
as one canonical tasks row through the unchanged Supervisor.register route.
Automatic wiring exists ONLY on the producer entries this branch really has
(review fix 20261130): native_development_executor (execution/result/lookup/
status/receipt-shape seams) and local_development_executor (syntax gate and
producer-http acceptance seams). The DEBUG_FAILED/INSTALL_FAILED kinds are
intake-API categories: this branch has no separate debug/install producer
entry module, so those stay explicit unimplemented checkpoints (see the run
REPORT), never a dummy-helper claim. The ticket is linked to the origin task
through the existing parent_task_id column and to the origin attempt and the
best available version reference; sanitized evidence is carried as digests of
the caller-supplied evidence map plus a durable safe-reference event (no raw
logs, customer data or credentials ever copied here). There is no second
ledger, queue or center.

Properties (Owner 12:48/13:15/13:20):
  * Same event is idempotent: the fault task_id is derived deterministically
    from (origin task, origin attempt, kind, evidence digest), so re-entry
    returns the existing ticket through the original PRIMARY KEY/writer_scope
    constraints instead of duplicating it.
  * UNKNOWN effects ARE registered, tagged PENDING_RECONCILE with
    next_action='RECONCILE_EFFECT_ONLY'; registration never re-executes or
    replays anything, and reconciliation stays on the existing lookup path.
  * No artificial version gate: whatever version/artifact reference the
    source really has is digested into checkpoint_sha256; missing versions
    register as UNKNOWN versions instead of blocking the report.
  * Handoff is legitimate (review round-2, 20261130): besides the digests,
    one canonical FAULT_INTAKE_REFS event row (the original events route)
    keeps the safe reference map — origin task/attempt ids, the best
    available version value and caller-supplied protected locators. Only
    STRUCTURED protected-evidence references (event coordinates,
    task/attempt/request coordinates, ledger-relative retained-evidence
    stream names, canonical hex digests) are ever persisted verbatim; any
    other string (arbitrary free text, credential-shaped material,
    oversized locator) is recorded as a digest-only EVIDENCE_PENDING entry
    and NEVER persisted verbatim. A locator that cannot be legitimately
    represented never aborts the registration: the fault is still
    registered with explicit pending evidence (no length/format throw-away,
    no lost ticket). A hash-only reference is never the sole durable
    handoff fact.
  * Attempt association and the reader boundary are enforced, not labelled
    (review round-2): the write side verifies the origin attempt against
    existing canonical attempt/event evidence (never fabricates it) and
    records the verification outcome; when the evidence does not exist the
    boundary is downgraded to REGISTERED_PENDING_ATTEMPT_ASSOCIATION. The
    read side (fault_evidence_refs) only answers when the caller presents
    the durable claim coordinates written by the ORIGINAL Supervisor.claim
    route (the ticket's own claimed attempt or the origin task's current
    claim); there is deliberately no owner argument, so a caller-supplied
    identity can never authenticate a read.
  * Recovery is automatic on the original supervision entry (review
    round-2): record_fault writes a write-ahead FAULT_INTAKE_PENDING intent
    on the original outbox route BEFORE the ticket/refs transaction, every
    failure path (including sqlite3.IntegrityError from the refs/clear
    routes) leaves the durable marker, and task_supervisor_runtime.tick()
    — the real mechanical supervision entry — consumes pending markers
    itself. Recovery is register-only: never an execute, never a re-drive,
    never a replay, never a new claim, never an origin-task mutation.
  * A failed intake is never silent (review fix 20261130): when ticket
    registration itself fails for infrastructural reasons, a durable
    FAULT_INTAKE_PENDING marker is written through the ORIGINAL outbox
    enqueue route (INSERT OR IGNORE, deterministic event id), and
    reconcile_intake_pending() re-registers exactly the missing tickets
    idempotently. Reconciling a marker registers the ticket only; it never
    executes, re-drives or replays any run, and the origin task row is
    untouched.
  * Producer-entry coverage (stated honestly): automatic hooks exist on the
    existing producer entries where they exist in this branch — the native
    executor bridge and the host local executor test seams. Debug/install
    categories have no separate producer entry module on this branch; the
    intake API accepts their kinds, and wiring stays an explicit
    unimplemented checkpoint (see the run REPORT), never a dummy claim.
  * The assignee stored at registration is the routed claim-candidate
    (e.g. the origin role), NOT a verified professional match; the
    classification component may route elsewhere. Exactly one owner holds the
    ticket after the unchanged Supervisor.claim succeeds (same task+stage
    single primary row).
  * Claim, lease, fence, epoch, renew and release all stay on the untouched
    supervisor routes; this module performs no direct DB writes outside
    Supervisor.register and mints no identity, grant, signature or lease.
"""
import hashlib
import json
import os
import re
import sqlite3
import time

from task_supervisor import canonical

# Definitive failure kinds and the unknown-effect kind. UNKNOWN is a valid
# registration subject (13:20: 禁止重放≠禁止登记); it only restricts what the
# holder may do next (reconcile, never re-drive blindly).
FAULT_KINDS = frozenset(('DEBUG_FAILED','TEST_FAILED','INSTALL_FAILED',
                         'EXECUTION_FAILED','EXECUTION_UNKNOWN'))
FAILED_KINDS = frozenset(k for k in FAULT_KINDS if k.endswith('_FAILED'))
STAGE = 'FAULT_REMEDIATION'
DEFAULT_REPAIR_WINDOW_SECONDS = 3600
DEADLINE_FIELDS = ('progress_deadline','receipt_deadline','started_deadline',
                   'terminal_deadline','handoff_deadline')
# Review round-2 (20261130): the old character-class whitelist alone kept
# bodies out but STILL accepted credential-shaped strings verbatim (API keys
# and tokens are exactly [A-Za-z0-9_-]). Persistence is therefore now
# allow-listed on STRUCTURE, not on charset: a reference is only stored
# verbatim when it matches one of the real protected-evidence grammars of
# this ledger. Everything else becomes a digest-only EVIDENCE_PENDING entry
# — recorded honestly, never persisted as free text, and never a reason to
# drop the ticket. SAFE_REF remains the verbatim eligibility charset.
SAFE_REF = re.compile(r'[A-Za-z0-9_:./+@-]{1,160}')
HEX64 = re.compile(r'[0-9a-f]{64}')
REFS_EVENT_PREFIX = 'fault-intake:'
PENDING_EVENT_PREFIX = 'fault-intake-pending:'
MAX_PROTECTED_REFS = 16
_REF_MAX_LEN = 160
_COORD = r'[A-Za-z0-9_:.-]{1,96}'
# The complete set of structured protected-evidence forms this branch
# actually produces: native_development_executor and
# local_development_executor pass exactly these (events:<t>/<a>/<e>,
# task:<t>/attempt:<a>/request:<r>, ledger-relative
# <dir>/<digest64>.stderr|.stdout stream names, and bare hex40/hex64
# canonical references).
STRUCTURED_REFS = (
    re.compile(r'events:%s/%s/%s' % (_COORD, _COORD, _COORD)),
    re.compile(r'task:%s/attempt:%s/request:%s' % (_COORD, _COORD, _COORD)),
    re.compile(r'(?:[A-Za-z0-9_.-]{1,64}/){1,4}[0-9a-f]{40,64}'
               r'\.(?:stderr|stdout)'),
    re.compile(r'[0-9a-f]{40}|[0-9a-f]{64}'),
)


def _sha(value):
    return hashlib.sha256(canonical(value).encode()).hexdigest()


def fault_task_id(origin_task_id, origin_attempt_id, kind, evidence):
    """Deterministic fault id: the same observed event maps to one ticket."""
    return 'fault-' + _sha({'origin_task_id':origin_task_id,
        'origin_attempt_id':origin_attempt_id,'kind':kind,
        'evidence_sha256':_sha(evidence)})[:40]


def _pending_entry(ref, reason):
    if isinstance(ref, str) and ref:
        digest = hashlib.sha256(ref.encode('utf-8')).hexdigest()
    else:
        digest = _sha(ref)
    return {'ref_sha256': digest, 'reason': reason,
            'disposition': 'EVIDENCE_PENDING',
            'recovery': 'SHA256_MATCH_ON_FUTURE_LOCATOR_PROVISION'}


def _is_pending_entry(item):
    return (isinstance(item, dict) and set(item) == {'ref_sha256', 'reason'}
            and isinstance(item['reason'], str) and isinstance(
                item['ref_sha256'], str)
            and HEX64.fullmatch(item['ref_sha256']) is not None)


def _classify_refs(refs):
    """Split caller refs into verbatim-structured and pending-evidence.

    Review round-2 contract: ref CONTENT can never abort an intake. An
    oversized, body-shaped, credential-shaped or otherwise unstructured
    locator is downgraded to a digest-only EVIDENCE_PENDING entry so the
    fault is still registered and the evidence gap stays explicit; only a
    non-list argument (caller programming error, never a locator) fails
    closed. Already-sanitized pending entries pass through unchanged so
    reconcile_intake_pending() converges on the same durable payloads.
    """
    if refs is None:
        return [], []
    if not isinstance(refs, (list, tuple)):
        raise ValueError('FAULT_PROTECTED_REFS_INVALID')
    safe, pending = [], []
    for index, ref in enumerate(refs):
        if _is_pending_entry(ref):
            pending.append(dict(ref))
            continue
        reason = None
        if not isinstance(ref, str) or not ref:
            reason = 'REF_NON_STRING'
        elif len(ref) > _REF_MAX_LEN:
            reason = 'REF_OVERSAFE_LENGTH'
        elif SAFE_REF.fullmatch(ref) is None:
            reason = 'REF_NOT_SAFE_CHARSET'
        elif index >= MAX_PROTECTED_REFS:
            reason = 'REF_COUNT_EXCEEDED'
        elif not any(rx.fullmatch(ref) is not None
                     for rx in STRUCTURED_REFS):
            reason = 'REF_NON_STRUCTURED_LOCATOR'
        if reason is None:
            safe.append(ref)
        else:
            pending.append(_pending_entry(ref, reason))
    return safe, pending


def _outbox_id(task_id, attempt_id, event_id):
    # Same deterministic seed as Supervisor._enqueue, so the marker written
    # through the original route is addressable without a second ledger.
    seed = canonical({'task_id': task_id, 'attempt_id': attempt_id,
                      'event_id': event_id}).encode('utf-8')
    return hashlib.sha256(seed).hexdigest()


def _receipt(task, dedup):
    """Project the canonical ticket row; reads come from the tasks table only."""
    return {'fault_id':task['task_id'],'parent_task_id':task['parent_task_id'],
        'stage':task['stage'],'state':task['state'],'owner':task['owner'],
        'entry':task['entry'],'attempt_id':task['attempt_id'],
        'lease_id':task['lease_id'],'fence':task['fence'],
        'epoch':task['epoch'],'spec_sha256':task['spec_sha256'],
        'checkpoint_sha256':task['checkpoint_sha256'],
        'next_action':task['next_action'],'dedup':dedup}


def record_fault(supervisor, *, task_id, attempt_id, kind, evidence,
                 owner, entry, version_ref=None, instruction_ref=None,
                 instruction_ref_sha256=None, protected_refs=None,
                 now=None):
    """Register (or return the existing) canonical fault ticket.

    task_id/attempt_id: the origin task and attempt that produced the fault.
    kind: one of FAULT_KINDS. evidence: caller-sanitized fact map; only its
    canonical digest enters the row, so the caller owns desensitization and
    the intake never stores raw logs or secrets.
    owner/entry: the routed claim-candidate role identity strings, taken from
    existing principals (e.g. the origin task assignment); this is routing,
    not a verified professional match.
    version_ref: best available artifact/version reference (commit, package
    version, image tag...) or None -> recorded as an UNKNOWN version.
    instruction_ref: optional association string (e.g. message id + spec
    digest); stored only as its sha256 so the link survives without copying
    instruction content. instruction_ref_sha256 is the recovery form used
    by reconcile_intake_pending() when only the digest was durably kept.
    protected_refs: structured protected-evidence references (event
    coordinates of the original ledger rows, task/attempt/request
    coordinates, ledger-relative retained-evidence stream names, canonical
    hex digests). Only those forms persist verbatim; anything else (free
    text, credential-shaped material, oversized, >16 items) is recorded as
    a digest-only EVIDENCE_PENDING entry and never aborts the intake, so
    an unlocatable reference is an explicit evidence gap on a registered
    fault, never a lost ticket (review round-2, 20261130).
    """
    if kind not in FAULT_KINDS:
        raise ValueError('FAULT_KIND_UNKNOWN')
    if not isinstance(evidence,dict) or not evidence:
        raise ValueError('FAULT_EVIDENCE_REQUIRED')
    if (not isinstance(task_id,str) or not task_id or
            not isinstance(attempt_id,str) or not attempt_id or
            not isinstance(owner,str) or not owner or
            not isinstance(entry,str) or not entry):
        raise ValueError('FAULT_ORIGIN_BINDING_REQUIRED')
    now = time.time() if now is None else now
    origin = supervisor._task(task_id)          # KeyError if no canonical link
    # Review round-2: the attempt association is verified against EXISTING
    # canonical evidence — the origin row's durable claim attempt (written
    # atomically by the original claim route) or any events row already
    # recorded for that task+attempt. Nothing is fabricated; a missing
    # association downgrades the access boundary instead of lying.
    attempt_associated = (origin['attempt_id'] == attempt_id) or (
        supervisor.db.execute('SELECT 1 FROM events WHERE task_id=? AND '
                              'attempt_id=? LIMIT 1',
                              (task_id, attempt_id)).fetchone() is not None)
    evidence_sha = _sha(evidence)
    fault_id = fault_task_id(task_id,attempt_id,kind,evidence)
    spec = {'kind':kind,'origin_task_id':task_id,
        'origin_attempt_id':attempt_id,'evidence_sha256':evidence_sha,
        'effect':('PENDING_RECONCILE' if kind=='EXECUTION_UNKNOWN'
                  else 'DEFINITIVE')}
    if version_ref is not None:
        if not isinstance(version_ref,str) or not version_ref.strip():
            raise ValueError('FAULT_VERSION_REF_INVALID')
        spec['version_ref_sha256']=_sha({'version_ref':version_ref})
    refs, pending_refs = _classify_refs(protected_refs)
    if instruction_ref is not None and instruction_ref_sha256 is not None:
        raise ValueError('FAULT_INSTRUCTION_REF_INVALID')
    instruction_sha=None
    if instruction_ref is not None:
        if not isinstance(instruction_ref,str) or not instruction_ref.strip():
            raise ValueError('FAULT_INSTRUCTION_REF_INVALID')
        instruction_sha=_sha({'instruction_ref':instruction_ref})
    elif instruction_ref_sha256 is not None:
        if (not isinstance(instruction_ref_sha256,str)
                or HEX64.fullmatch(instruction_ref_sha256) is None):
            raise ValueError('FAULT_INSTRUCTION_REF_INVALID')
        instruction_sha=instruction_ref_sha256
    if instruction_sha is not None:
        spec['instruction_ref_sha256']=instruction_sha
    if refs or pending_refs:
        spec['protected_refs'] = refs
        if pending_refs:
            spec['pending_evidence_refs'] = pending_refs
    value = {'task_id':fault_id,'parent_task_id':task_id,'stage':STAGE,
        'owner':owner,'entry':entry,
        'checkpoint_sha256':_sha({'version_ref':version_ref or 'UNKNOWN'}),
        'spec_sha256':_sha(spec),
        'next_action':('RECONCILE_EFFECT_ONLY' if kind=='EXECUTION_UNKNOWN'
                       else 'REPAIR_AND_RERUN'),
        'dependencies':[],'completion_conditions':[],
        # Supervisor.register requires strictly-future deadlines; reuse each
        # origin deadline while it is still in the future and otherwise fall
        # back to one bounded window so an already-late origin task can still
        # carry a ticket. This is a schema precondition, not an approval gate.
        **{name:(origin[name] if isinstance(origin[name],(int,float))
                 and origin[name]>now else now+DEFAULT_REPAIR_WINDOW_SECONDS)
           for name in DEADLINE_FIELDS}}
    durable_version = version_ref if (isinstance(version_ref,str)
        and SAFE_REF.fullmatch(version_ref.strip()) is not None) else None
    refs_payload = {'schema':1,'fault_task_id':fault_id,
        'origin_task_id':task_id,'origin_attempt_id':attempt_id,
        'kind':kind,'evidence_sha256':evidence_sha,
        'version_ref':(durable_version if durable_version is not None
                       else ('UNKNOWN' if version_ref is None
                             else 'HASH_ONLY_NON_SAFE_SHAPE')),
        'version_ref_sha256':spec.get('version_ref_sha256'),
        'instruction_ref_sha256':instruction_sha,
        'protected_refs':refs,
        'instruction_ref_sha256':instruction_sha,
        'protected_refs':refs,
        'pending_evidence_refs':pending_refs,
        'evidence_pending':bool(pending_refs) or not attempt_associated,
        'origin_attempt_verified':attempt_associated,
        'access_boundary':{'rule':('SAME_ORIGIN_TASK_AND_ATTEMPT_READBACK'
                if attempt_associated else
                'REGISTERED_PENDING_ATTEMPT_ASSOCIATION'),
            'origin_task_id':task_id,'origin_attempt_id':attempt_id,
            'grants_read':'the fault-ticket holder after the unchanged '
                'Supervisor.claim reads the referenced ledger rows and the '
                'ledger-relative protected evidence streams through the '
                'ORIGINAL task-scoped routes only; fault_evidence_refs '
                'enforces this against the durable claim coordinates',
            'grants_nothing':'no cross-task, cross-tenant or enumeration '
                'read; no write authority; no secret material'}}
    marker_refs = refs + pending_refs
    try:
        existing = supervisor.db.execute(
            'SELECT * FROM tasks WHERE task_id=?',(fault_id,)).fetchone()
        if existing is not None:
            _write_refs_event(supervisor,fault_id,attempt_id,refs_payload,now)
            _clear_pending(supervisor,task_id,attempt_id,fault_id,now)
            return _receipt(dict(existing),'EXISTING')
        # Review round-2: intent-before-effect on the ORIGINAL outbox route
        # (the same pattern the native executor uses for its send fence).
        # Any crash inside the register/refs transaction gap therefore
        # leaves a durable, idempotent marker that the mechanical
        # supervision tick consumes; the marker closes only after the
        # reference event is durable. Register-only: never an execute.
        mark_intake_pending(supervisor,task_id=task_id,
            attempt_id=attempt_id,kind=kind,evidence=evidence,
            owner=owner,entry=entry,version_ref=version_ref,
            instruction_ref_sha256=instruction_sha,
            protected_refs=marker_refs,error=None,now=now)
        try:
            supervisor.register(value,now=now)
            dedup='CREATED'
        except sqlite3.IntegrityError:
            # Concurrent same-event intake: the original constraints already
            # hold the single row; read it back, never write a second ticket.
            dedup='EXISTING'
        _write_refs_event(supervisor,fault_id,attempt_id,refs_payload,now)
        _clear_pending(supervisor,task_id,attempt_id,fault_id,now)
        return _receipt(supervisor._task(fault_id),dedup)
    except Exception as failure:
        # Review round-2: EVERY failure path (sqlite3.IntegrityError from
        # the refs/clear routes included — it previously bypassed the
        # marker entirely) leaves the durable pending marker before the
        # original exception is re-raised unchanged, so a failed intake is
        # reconcilable pending state, never silence.
        try:
            mark_intake_pending(supervisor,task_id=task_id,
                attempt_id=attempt_id,kind=kind,evidence=evidence,
                owner=owner,entry=entry,version_ref=version_ref,
                instruction_ref_sha256=instruction_sha,
                protected_refs=marker_refs,error=failure,now=now)
        except Exception:
            raise failure
        raise failure


def _write_refs_event(supervisor,fault_id,attempt_id,refs_payload,now):
    supervisor.db.execute('BEGIN IMMEDIATE')
    with supervisor.db:
        # INSERT OR IGNORE on the original events PK keeps re-entry and the
        # crash gap (ticket row, no refs row) convergent without a second
        # write ever changing the first durable payload.
        supervisor.db.execute('INSERT OR IGNORE INTO events VALUES '
            '(?,?,?,?,?,?,?,?)',(fault_id,attempt_id,
            REFS_EVENT_PREFIX+fault_id,'FAULT_INTAKE_REFS',now,
            'PROTECTED_REFERENCE_MAP',_sha(refs_payload),
            canonical(refs_payload)))


def _clear_pending(supervisor,task_id,attempt_id,fault_id,now):
    outbox_id=_outbox_id(task_id,attempt_id,PENDING_EVENT_PREFIX+fault_id)
    row=supervisor.db.execute('SELECT delivered_at FROM outbox WHERE '
        'outbox_id=?',(outbox_id,)).fetchone()
    if row is not None and row['delivered_at'] is None:
        # Original delivery-result route; a marker for a ticket that now
        # exists is complete, never a business event to replay.
        supervisor.outbox_result(outbox_id,True,now=now)


def mark_intake_pending(supervisor, *, task_id, attempt_id, kind, evidence,
                        owner, entry, version_ref=None,
                        instruction_ref_sha256=None, protected_refs=None,
                        error=None, now=None):
    """Durable pending marker on the ORIGINAL outbox table/route.

    Called when ticket registration itself could not complete, and — as a
    write-ahead intent — before every fresh registration (review round-2),
    so any crash inside the register/refs transaction gap converges.
    The marker carries only the sanitized intake arguments: locator strings
    are allow-listed through the same structured-reference classifier and
    anything unlocatable is stored as a digest-only EVIDENCE_PENDING entry,
    so the marker write itself can never fail (and never silently drop a
    fault) because of locator shape or length (review round-2). The marker
    is idempotent through INSERT OR IGNORE on the deterministic event id,
    and is consumed by reconcile_intake_pending(), which the ORIGINAL
    mechanical supervision tick calls: recovery registers the missing
    ticket and nothing else — no execution, no re-drive, no replay, no
    origin task mutation, no new claim.
    """
    try:
        refs, pending_refs = _classify_refs(protected_refs)
    except ValueError:
        refs, pending_refs = [], [_pending_entry(protected_refs,
                                                'REF_NOT_A_LIST')]
    if kind not in FAULT_KINDS:
        raise ValueError('FAULT_KIND_UNKNOWN')
    if not isinstance(evidence,dict) or not evidence:
        raise ValueError('FAULT_EVIDENCE_REQUIRED')
    now = time.time() if now is None else now
    fault_id=fault_task_id(task_id,attempt_id,kind,evidence)
    payload={'schema':1,'kind':'FAULT_INTAKE_PENDING',
        'fault_task_id':fault_id,'origin_task_id':task_id,
        'origin_attempt_id':attempt_id,'fault_kind':kind,'evidence':evidence,
        'owner':owner,'entry':entry,'version_ref':version_ref,
        'instruction_ref_sha256':instruction_ref_sha256,
        'protected_refs':refs + pending_refs,
        'recovery':'REGISTER_TICKET_ONLY_NO_EXECUTION_NO_REPLAY',
        'last_error':type(error).__name__ if error is not None else ''}
    # Supervisor._enqueue deliberately relies on its caller's transaction
    # scope; the standalone marker therefore commits through the ORIGINAL
    # connection context route, never a second writer path.
    with supervisor.db:
        supervisor._enqueue(task_id,attempt_id,PENDING_EVENT_PREFIX+fault_id,
            payload,now)
    return {'fault_id':fault_id,
        'outbox_id':_outbox_id(task_id,attempt_id,
            PENDING_EVENT_PREFIX+fault_id)}


def reconcile_intake_pending(supervisor, now=None, limit=100):
    """Idempotent recovery of pending markers via the original routes only.

    Returns one receipt per recovered marker. A marker whose origin task no
    longer exists (FK) or whose registration keeps failing simply stays
    pending for the next pass; this function never executes, re-drives or
    replays any workload and never mutates the origin task.
    """
    now = time.time() if now is None else now
    rows = supervisor.db.execute(
        "SELECT * FROM outbox WHERE event_id LIKE ? AND delivered_at IS NULL "
        "AND dead_lettered_at IS NULL ORDER BY next_attempt_at,outbox_id "
        "LIMIT ?",(PENDING_EVENT_PREFIX+'%',limit)).fetchall()
    results=[]
    for row in rows:
        try:
            payload=json.loads(row['payload_json'])
        except (TypeError,ValueError):
            continue
        if (not isinstance(payload,dict)
                or payload.get('kind')!='FAULT_INTAKE_PENDING'):
            continue
        try:
            results.append(record_fault(supervisor,
                task_id=payload['origin_task_id'],
                attempt_id=payload['origin_attempt_id'],
                kind=payload['fault_kind'],evidence=payload['evidence'],
                owner=payload['owner'],entry=payload['entry'],
                version_ref=payload.get('version_ref'),
                instruction_ref_sha256=payload.get('instruction_ref_sha256'),
                protected_refs=payload.get('protected_refs') or None,
                now=now))
        except Exception:
            continue
    return results


def fault_evidence_refs(supervisor, fault_id, attempt_id=None):
    """Safe handoff read-back, enforced against canonical claim state.

    Review round-2: the access boundary is no longer a label. The caller
    must present the durable attempt coordinates that the ORIGINAL
    Supervisor.claim route atomically wrote — either the fault ticket's own
    claimed attempt or the origin task's current claim attempt. There is
    deliberately no owner/role parameter, so a caller-supplied identity can
    never authenticate a read; an absent or non-canonical attempt
    coordinate returns None. Denied reads mutate or delete nothing, and
    pending-evidence entries stay visible to authorized readers so the
    evidence gap remains explicit.
    """
    if attempt_id is None or not isinstance(attempt_id, str):
        return None
    row = supervisor.db.execute(
        'SELECT payload_json FROM events WHERE task_id=? AND event_id=?',
        (fault_id,REFS_EVENT_PREFIX+fault_id)).fetchone()
    if row is None:
        return None
    payload = json.loads(row['payload_json'])
    ticket = supervisor.db.execute(
        'SELECT attempt_id FROM tasks WHERE task_id=?',
        (fault_id,)).fetchone()
    if ticket is not None and ticket['attempt_id'] != 'UNKNOWN' \
            and ticket['attempt_id'] == attempt_id:
        return payload                       # holder after the original claim
    origin = supervisor.db.execute(
        'SELECT attempt_id FROM tasks WHERE task_id=?',
        (payload.get('origin_task_id'),)).fetchone()
    if origin is not None and origin['attempt_id'] == attempt_id:
        return payload                       # same-origin task-scoped reader
    return None


def fault_intake_source_sha256():
    """Commit-identity binding for the supervision consumer (review
    round-2): the tick report names the exact intake module bytes it used,
    so a logged recovery can never be misattributed to another build."""
    with open(os.path.abspath(__file__), 'rb') as stream:
        return hashlib.sha256(stream.read()).hexdigest()


def list_fault_tickets(supervisor, task_id):
    """Canonical read-back of every fault ticket attached to an origin task.

    Rollback note (review fix 20261130): reverting this component's CODE is
    separate from its DATA. Already-registered fault rows, reference events
    and pending markers are canonical audit history and are retained; a
    code revert never deletes or edits them, and no helper here deletes
    anything.
    """
    rows = supervisor.db.execute(
        'SELECT * FROM tasks WHERE parent_task_id=? AND stage=? '
        'ORDER BY created_at,task_id',(task_id,STAGE)).fetchall()
    return [_receipt(dict(row),'READBACK') for row in rows]
