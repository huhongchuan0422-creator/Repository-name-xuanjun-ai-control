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
    handoff fact. Version references obey the SAME contract (review
    round-3, slice A): only a version that passes the structured safe
    grammar persists verbatim; anything else — credential-shaped material
    in particular — is kept protectively as its digest (never in plain in
    tasks, events or the durable marker) and the fault is still registered.
    Protected coordinates additionally persist verbatim only when the
    original trusted ledger read path can resolve them (an events:
    coordinate must name a real row); request/stream coordinates this
    component cannot resolve in-ledger follow the same honest
    EVIDENCE_PENDING digest path — grammar is never treated as trust.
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
HEX40_OR_64 = re.compile(r'[0-9a-f]{40}|[0-9a-f]{64}')
REFS_EVENT_PREFIX = 'fault-intake:'
PENDING_EVENT_PREFIX = 'fault-intake-pending:'
MAX_PROTECTED_REFS = 16
_REF_MAX_LEN = 160
_COORD = r'[A-Za-z0-9_:.-]{1,96}'
# Review round-3 (review-02aa5bce, slice A): the pending-entry schema is
# unified — the marker, the refs payload and every recovery pass carry the
# SAME four-key entry, and passthrough preserves the original digest (a
# pending entry must never be re-hashed into identity drift).
PENDING_DISPOSITION = 'EVIDENCE_PENDING'
PENDING_RECOVERY = 'SHA256_MATCH_ON_FUTURE_LOCATOR_PROVISION'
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
_EVENTS_COORD = re.compile(r'events:([^/]+)/([^/]+)/(.+)$')
# Review round-3 (slice E): the durable native receipt shape written by
# native_development_executor; a trusted FAILED receipt of EXACTLY this
# shape is a read-only fact the mechanical tick can reconcile from.
_NATIVE_RECEIPT_FIELDS = {'schema', 'execution_id', 'candidate_sha256',
                          'code_commit', 'test_plan_sha256', 'state',
                          'isolation', 'tests_executed', 'result_sha256'}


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
            'disposition': PENDING_DISPOSITION,
            'recovery': PENDING_RECOVERY}


def _is_pending_entry(item):
    # Review round-3 (slice B): the canonical four-key schema IS the
    # persisted shape; the historical two-key form is recognised too and
    # normalised WITHOUT touching its digest, so no pass ever re-hashes a
    # pending entry (identity drift destroyed the future-locator match).
    if not isinstance(item, dict):
        return False
    keys = set(item)
    if keys not in (({'ref_sha256', 'reason'}),
                    ({'ref_sha256', 'reason', 'disposition', 'recovery'})):
        return False
    if keys != {'ref_sha256', 'reason'} and (
            item.get('disposition') != PENDING_DISPOSITION
            or item.get('recovery') != PENDING_RECOVERY):
        return False
    return (isinstance(item['reason'], str)
            and isinstance(item['ref_sha256'], str)
            and HEX64.fullmatch(item['ref_sha256']) is not None)


def _pending_passthrough(item):
    return {'ref_sha256': item['ref_sha256'], 'reason': item['reason'],
            'disposition': PENDING_DISPOSITION, 'recovery': PENDING_RECOVERY}


def _structured_reference(value):
    # Review round-3 (slice A): ONE safe-reference contract for versions
    # and for typed protected refs: charset AND grammar, not charset alone.
    # A credential-shaped string (API keys are exactly [A-Za-z0-9_-]) is
    # never persisted verbatim anywhere; it stays protected as a digest.
    return (isinstance(value, str)
            and SAFE_REF.fullmatch(value) is not None
            and any(rx.fullmatch(value) is not None for rx in STRUCTURED_REFS))


def _reference_resolvable(supervisor, ref):
    # Review round-3 (slice A, owner correction 2026-11-30): a locator is
    # TYPED only if the ORIGINAL trusted ledger read path can resolve it.
    # Bare hex digests are already protective digests themselves (no body,
    # verbatim-safe). events:t/a/e resolves against the events rows. The
    # task:/attempt:/request: coordinate names a request outside this
    # component's ledger reads, and the retained-evidence stream names live
    # in the runner evidence directory, not in the ledger — neither can be
    # verified here, so they follow the honest digest-only EVIDENCE_PENDING
    # path instead of their grammar being treated as trust. Without a
    # supervisor read context nothing claimable persists verbatim.
    if HEX40_OR_64.fullmatch(ref) is not None:
        return True
    match = _EVENTS_COORD.fullmatch(ref)
    if match is not None:
        if supervisor is None:
            return False
        return supervisor.db.execute(
            'SELECT 1 FROM events WHERE task_id=? AND attempt_id=? AND '
            'event_id=? LIMIT 1', match.groups()).fetchone() is not None
    return False


def _classify_refs(refs, supervisor=None):
    """Split caller refs into verbatim-structured and pending-evidence.

    Review round-2 contract: ref CONTENT can never abort an intake. An
    oversized, body-shaped, credential-shaped or otherwise unstructured
    locator is downgraded to a digest-only EVIDENCE_PENDING entry so the
    fault is still registered and the evidence gap stays explicit; only a
    non-list argument (caller programming error, never a locator) fails
    closed. Review round-3 (slice A): an events: coordinate only persists
    verbatim when the referenced ledger row exists (typed, not decorative);
    already-sanitized pending entries pass through UNCHANGED so
    reconcile_intake_pending() converges on the same durable payloads.
    """
    if refs is None:
        return [], []
    if not isinstance(refs, (list, tuple)):
        raise ValueError('FAULT_PROTECTED_REFS_INVALID')
    safe, pending = [], []
    for index, ref in enumerate(refs):
        if _is_pending_entry(ref):
            pending.append(_pending_passthrough(ref))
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
        elif not _reference_resolvable(supervisor, ref):
            reason = 'REF_UNRESOLVED_COORDINATE'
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


def _claim_lineage(supervisor, task, attempt_id):
    """Original task-scoped claim lineage (slice C), UNKNOWN-intolerant.

    Mirrors Supervisor._attempt_id_used — the predicate the ORIGINAL claim
    routes use to decide whether an attempt belongs to a task's durable
    claim history — except that (a) the placeholder UNKNOWN is NEVER a
    valid claim coordinate here, and (b) the intake module's own
    FAULT_INTAKE_REFS/PENDING meta-events do not count as lineage: a
    reference coordinate inherited onto a fault ticket is not a claim that
    ticket ever made.
    """
    if not isinstance(attempt_id, str) or attempt_id == 'UNKNOWN':
        return False
    if task['attempt_id'] == attempt_id:
        return True
    binding = (task['task_id'], attempt_id)
    return supervisor.db.execute(
        "SELECT 1 FROM events WHERE task_id=? AND attempt_id=? AND event_id"
        " NOT LIKE 'fault-intake%'"
        ' UNION ALL SELECT 1 FROM revocation_drains WHERE task_id=? AND '
        'attempt_id=? LIMIT 1', binding + binding).fetchone() is not None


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
                 owner, entry, version_ref=None, version_ref_sha256=None,
                 instruction_ref=None,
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
    version, image tag...) or None -> recorded as an UNKNOWN version. Review
    round-3 (slice A): only references that pass the SAME structured safe
    contract as protected refs persist verbatim; anything else is kept
    protectively as its digest (HASH_ONLY_NON_SAFE_SHAPE), never in plain —
    and the fault is still registered. version_ref_sha256 is the recovery
    form reconcile uses when only the digest was durably kept.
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
    # Review round-2/3 (slice C): association is verified against the
    # ORIGINAL task-scoped claim lineage (the durable claimed attempt the
    # Supervisor.claim route wrote, or real ledger events / revocation
    # records under that task+attempt — the same lineage predicate the
    # claim route itself uses). The intake module's own FAULT_INTAKE_REFS
    # / PENDING meta-events never count (an inherited reference coordinate
    # is not a claim this task made) and the pre-claim UNKNOWN placeholder
    # never verifies. Nothing is fabricated; a missing association
    # downgrades the access boundary instead of lying. Caller authentication
    # itself stays in the trusted bootstrap consumer (deployment domain);
    # this boundary is lineage, not an identity oracle.
    attempt_associated = _claim_lineage(supervisor, origin, attempt_id)
    evidence_sha = _sha(evidence)
    fault_id = fault_task_id(task_id,attempt_id,kind,evidence)
    spec = {'kind':kind,'origin_task_id':task_id,
        'origin_attempt_id':attempt_id,'evidence_sha256':evidence_sha,
        'effect':('PENDING_RECONCILE' if kind=='EXECUTION_UNKNOWN'
                  else 'DEFINITIVE')}
    if version_ref is not None and version_ref_sha256 is not None:
        raise ValueError('FAULT_VERSION_REF_INVALID')
    # Review round-3 (slice A): ONE safe-reference contract for versions
    # and typed protected refs (charset AND grammar AND resolvability).
    # A credential-shaped version never enters tasks/events/outbox in
    # plain; it survives protectively as a digest, and the fault is still
    # registered — a non-verbatimable version is an evidence gap, never a
    # lost ticket and never a new approval gate.
    if version_ref is not None:
        if not isinstance(version_ref,str) or not version_ref.strip():
            raise ValueError('FAULT_VERSION_REF_INVALID')
        version_fact = (version_ref if _structured_reference(version_ref)
                        else _sha({'version_ref':version_ref}))
    elif version_ref_sha256 is not None:
        if (not isinstance(version_ref_sha256,str)
                or HEX64.fullmatch(version_ref_sha256) is None):
            raise ValueError('FAULT_VERSION_REF_INVALID')
        version_fact = version_ref_sha256
    else:
        version_fact = 'UNKNOWN'
    if version_fact != 'UNKNOWN':
        # Same spec shape as before for versioned facts; an UNKNOWN version
        # keeps no version field (no artificial gate, unchanged business).
        spec['version_ref_sha256'] = _sha({'version_ref':version_fact})
    refs, pending_refs = _classify_refs(protected_refs, supervisor)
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
        'checkpoint_sha256':_sha({'version_ref':version_fact}),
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
    durable_version = (version_ref if _structured_reference(version_ref)
                       else version_fact if version_fact == 'UNKNOWN'
                       else 'HASH_ONLY_NON_SAFE_SHAPE')
    refs_payload = {'schema':1,'fault_task_id':fault_id,
        'origin_task_id':task_id,'origin_attempt_id':attempt_id,
        'kind':kind,'evidence_sha256':evidence_sha,
        'version_ref':durable_version,
        'version_ref_sha256':spec.get('version_ref_sha256'),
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
        refs, pending_refs = _classify_refs(protected_refs, supervisor)
    except ValueError:
        refs, pending_refs = [], [_pending_entry(protected_refs,
                                                'REF_NOT_A_LIST')]
    if kind not in FAULT_KINDS:
        raise ValueError('FAULT_KIND_UNKNOWN')
    if not isinstance(evidence,dict) or not evidence:
        raise ValueError('FAULT_EVIDENCE_REQUIRED')
    # Review round-3 (slice A): the write-ahead marker is durable on EVERY
    # fresh registration, so the marker payload follows the same safe-
    # reference contract as the refs event: a version that is not
    # structured-safe (credential-shaped material in particular) is stored
    # protectively as its digest here too — never in plain in the outbox.
    if version_ref is not None and not isinstance(version_ref, str):
        raise ValueError('FAULT_VERSION_REF_INVALID')
    marker_version = (version_ref
                      if _structured_reference(version_ref) else None)
    marker_version_sha = (None if version_ref is None or marker_version
                          is not None else _sha({'version_ref':version_ref}))
    now = time.time() if now is None else now
    fault_id=fault_task_id(task_id,attempt_id,kind,evidence)
    payload={'schema':1,'kind':'FAULT_INTAKE_PENDING',
        'fault_task_id':fault_id,'origin_task_id':task_id,
        'origin_attempt_id':attempt_id,'fault_kind':kind,'evidence':evidence,
        'owner':owner,'entry':entry,'version_ref':marker_version,
        'version_ref_sha256':marker_version_sha,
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
                version_ref_sha256=payload.get('version_ref_sha256'),
                instruction_ref_sha256=payload.get('instruction_ref_sha256'),
                protected_refs=payload.get('protected_refs') or None,
                now=now))
        except Exception:
            continue
    return results


def _native_ticket_args(supervisor, row):
    """Deterministic intake arguments rebuilt from ONE durable native
    receipt row (review round-3, slice E).

    Same evidence/refs/version construction native_development_executor's
    _fault_ticket_args performs live, so the rebuilt fault id converges on
    the ticket the seam would have registered — never a second ticket.
    Returns None unless the row is a canonical, exact-shape FAILED receipt
    (trusted by the same digest binding the reader uses)."""
    try:
        value = json.loads(row['payload_json'])
    except (TypeError, ValueError):
        return None
    if (not isinstance(value, dict)
            or set(value) != {'candidate_sha256', 'receipt'}
            or row['evidence_ref'] != _sha(value)
            or not isinstance(value['candidate_sha256'], str)
            or HEX64.fullmatch(value['candidate_sha256']) is None):
        return None
    receipt = value['receipt']
    if (not isinstance(receipt, dict)
            or set(receipt) != _NATIVE_RECEIPT_FIELDS
            or type(receipt['schema']) is not int or receipt['schema'] != 1
            or receipt['state'] != 'FAILED'
            or receipt['isolation'] != 'ISOLATED'
            or receipt['execution_id'] != value['candidate_sha256']
            or receipt['candidate_sha256'] != value['candidate_sha256']
            or type(receipt['tests_executed']) is not int
            or receipt['tests_executed'] < 1
            or not isinstance(receipt['code_commit'], str)
            or not receipt['code_commit'].strip()
            or any(not isinstance(receipt[k], str)
                   or HEX64.fullmatch(receipt[k]) is None
                   for k in ('test_plan_sha256', 'result_sha256'))):
        return None
    origin = 'events:%s/%s/%s' % (row['task_id'], row['attempt_id'],
                                  row['event_id'])
    task = supervisor._task(row['task_id'])    # KeyError -> caller skips
    return {'task_id': row['task_id'], 'attempt_id': row['attempt_id'],
        'kind': 'EXECUTION_FAILED',
        'evidence': {'source': 'native_development_executor',
            'execution_id': receipt['execution_id'],
            'code_commit': receipt['code_commit'],
            'tests_executed': receipt['tests_executed'],
            'result_sha256': receipt['result_sha256']},
        'owner': task['owner'], 'entry': task['entry'],
        'version_ref': receipt['code_commit'],
        'protected_refs': [origin, origin + ':intent',
            'native-execution-evidence/%s.stderr' % value['candidate_sha256'],
            'native-execution-evidence/%s.stdout' % value['candidate_sha256']]}


def reconcile_native_receipts(supervisor, now=None, limit=100):
    """Close the durable-receipt -> first-intake gap (review round-3, E).

    The write-ahead marker protects record_fault onward; the native seam
    commits the DEVELOPMENT_EXECUTION receipt in its own transaction and
    then attempts intake, so a process death between the two leaves a
    canonical FAILED receipt with neither ticket nor marker. The ORIGINAL
    mechanical tick therefore ALSO walks existing trusted receipt rows
    (read-only fact, same canonical/digest checks the executor's reader
    uses) and registers the missing ticket through the unchanged
    record_fault route. Register-only: never an execute, never a claim,
    never a re-drive, never an origin mutation; PASSED/UNKNOWN business
    outcomes are untouched. Deterministic ids make this convergent with
    any later seam pass — exactly one ticket per observed event.
    """
    now = time.time() if now is None else now
    rows = supervisor.db.execute(
        "SELECT * FROM events WHERE kind='DEVELOPMENT_EXECUTION' AND "
        "event_id LIKE 'development-execution:%' AND NOT EXISTS "
        "(SELECT 1 FROM tasks t WHERE t.parent_task_id=events.task_id "
        "AND t.stage=?) ORDER BY observed_at,task_id,event_id LIMIT ?",
        (STAGE, limit)).fetchall()
    results = []
    for row in rows:
        try:
            args = _native_ticket_args(supervisor, dict(row))
            if args is None:
                continue
            fault_id = fault_task_id(args['task_id'], args['attempt_id'],
                                     args['kind'], args['evidence'])
            if supervisor.db.execute('SELECT 1 FROM tasks WHERE task_id=?',
                                     (fault_id,)).fetchone() is not None:
                continue                      # ticket already durable
            results.append(record_fault(supervisor, now=now, **args))
        except Exception:
            continue                          # stays a reconcilable fact
    return results


def fault_evidence_refs(supervisor, fault_id, attempt_id=None):
    """Safe handoff read-back, enforced against canonical claim LINEAGE.

    Review round-2: the access boundary is not a label. Review round-3
    (slice C): the check is the ORIGINAL task-scoped claim-lineage
    predicate (what the unchanged claim routes use to decide an attempt
    belongs to a task's durable claim history), not an equality against one
    public attempt string. The pre-claim UNKNOWN placeholder NEVER reads
    (both branches — an unclaimed origin's placeholder string is public);
    the intake module's own reference meta-events never count as lineage,
    so an attempt a ticket never claimed cannot be validated by borrowing
    the meta-event row; a legitimate HISTORICAL claim attempt still reads
    read-only, with no re-execute and no re-claim required. There is
    deliberately no owner/role parameter: a caller-supplied identity cannot
    authenticate a read, and caller AUTHENTICATION (who presents the
    coordinates) stays the deployment-domain trusted consumer's job — this
    module enforces lineage, never poses as an identity oracle. Denied
    reads mutate or delete nothing, and pending-evidence entries stay
    visible to legitimate readers so the gap remains explicit.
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
        'SELECT * FROM tasks WHERE task_id=?',(fault_id,)).fetchone()
    if ticket is not None and _claim_lineage(supervisor, dict(ticket),
                                             attempt_id):
        return payload            # holder lineage: an attempt this ticket's
                                  # own task durably claimed (incl. history)
    origin = supervisor.db.execute(
        'SELECT * FROM tasks WHERE task_id=?',
        (payload.get('origin_task_id'),)).fetchone()
    if origin is not None and _claim_lineage(supervisor, dict(origin),
                                             attempt_id):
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


def plan_fault_repairs(items):
    """Plan independent fault points together; order shared state/dependencies.

    In-process execution projection only: no task/lease/queue/authority writes.
    resources are the caller's REAL shared config/state keys, not role names.
    Earlier input wins for a shared resource; explicit dependencies win first.
    """
    remaining = {item['id']: dict(item) for item in items}
    completed, waves = set(), []
    while remaining:
        wave, occupied = [], set()
        for key, item in remaining.items():
            resources = set(item.get('resources', ()))
            if (set(item.get('depends_on', ())) <= completed
                    and not occupied.intersection(resources)):
                wave.append(key)
                occupied.update(resources)
        if not wave:
            break
        waves.append(wave)
        completed.update(wave)
        for key in wave:
            del remaining[key]
    return {'execution_order': waves, 'items': [
        {'id': item['id'], 'executor_role': item.get('executor_role', 'UNKNOWN'),
         'dependency_group': list(item.get('resources', ())),
         'depends_on': list(item.get('depends_on', ())),
         'order': next((i for i, wave in enumerate(waves)
                        if item['id'] in wave), None)} for item in items],
        'unresolved': list(remaining)}


def execute_fault_repairs(items, handlers, *, chain_retest=None, max_workers=2):
    """Execute this original component's plan via caller's existing routes.

    This API does not grant permissions or install anything. Handlers use the
    existing authorized writer/lookup/rollback entry, NEVER a shared Supervisor
    connection across threads. Unrelated branches continue after a failure.
    Handler results are {status, changed, evidence_ref}; unexpected exceptions
    mean UNKNOWN effects, requiring lookup before any further action.
    Already completed changes are not reapplied. Whole-chain PASS requires a
    separate actual original-path chain_retest, not health/static success.
    """
    from concurrent.futures import ThreadPoolExecutor

    plan = plan_fault_repairs(items)
    by_id = {item['id']: item for item in items}
    results = {}

    def call(fn):
        try:
            value = dict(fn())
            value.setdefault('status', 'UNKNOWN')
            return value
        except Exception as exc:
            # No raw exception strings: callbacks may encounter secrets.
            return {'status': 'UNKNOWN', 'error_type': type(exc).__name__}

    def run(item):
        key = item['id']
        routes = handlers.get(key, {})
        result = dict(next(row for row in plan['items'] if row['id'] == key))
        result.update(status='NOT_RUN', reason=None, actual_result=None,
                      path_retest='NOT_RUN', reconciliation=None,
                      rollback={'method': item.get('rollback_ref',
                                 'NONE_READ_ONLY' if item.get('read_only')
                                 else 'UNKNOWN'), 'status': 'NOT_RUN'},
                      chain_retest='NOT_RUN')
        prior = item.get('observed_result')
        if prior is not None:
            result.update(status=prior['status'], actual_result=dict(prior),
                          reason='REUSED_ACTUAL_EVIDENCE_NO_REEXECUTION',
                          path_retest=prior.get('path_retest', 'NOT_RUN'))
            return result
        blocked = [dep for dep in item.get('depends_on', ())
                   if results[dep]['status'] != 'PASSED']
        if blocked:
            result['reason'] = 'DEPENDENCY_NOT_PASSED:' + ','.join(blocked)
            return result
        unknown_shared = [other for other, row in results.items()
                          if row['status'] == 'UNKNOWN' and
                          set(by_id[other].get('resources', ())).intersection(
                              item.get('resources', ()))]
        if unknown_shared:
            result['reason'] = 'SHARED_EFFECT_RECONCILE_ONLY:' + ','.join(unknown_shared)
            return result
        if not item.get('authorized', False):
            result['reason'] = item.get('not_run_reason', 'OUTSIDE_EXISTING_SCOPE')
            return result
        if 'apply' not in routes:
            result['reason'] = item.get('not_run_reason', 'ORIGINAL_ENTRY_NOT_SUPPLIED')
            return result
        if not item.get('read_only') and ('rollback' not in routes
                                          or not item.get('rollback_ref')):
            result['reason'] = 'ROLLBACK_ROUTE_NOT_SUPPLIED'
            return result
        actual = call(routes['apply'])
        result['actual_result'] = actual
        if actual.get('status') == 'UNKNOWN':
            if 'reconcile' not in routes:
                result.update(status='UNKNOWN', reason='RECONCILE_EFFECT_ONLY')
                return result
            actual = call(routes['reconcile'])
            result['reconciliation'] = actual
            if actual.get('status') == 'UNKNOWN':
                result.update(status='UNKNOWN', reason='RECONCILE_EFFECT_ONLY')
                return result
        result['status'] = actual.get('status', 'UNKNOWN')
        # Every changed point is retested on its original path, including a
        # known partial failure. No second apply or blind rollback for UNKNOWN.
        if actual.get('changed') or result['status'] == 'PASSED':
            test = call(routes['retest']) if 'retest' in routes else {'status': 'NOT_RUN'}
            result['path_retest'] = test['status']
            result['path_retest_result'] = test
            if result['status'] == 'PASSED' and test['status'] != 'PASSED':
                result['status'] = test['status']
        if actual.get('changed') and result['status'] != 'PASSED':
            rollback = (call(routes['rollback']) if 'rollback' in routes
                        else {'status': 'NOT_RUN'})
            result['rollback'].update(rollback)
            if rollback.get('status') == 'PASSED':
                result['rollback']['path_retest'] = (
                    call(routes['retest']) if 'retest' in routes
                    else {'status': 'NOT_RUN'})
            if rollback.get('status') == 'UNKNOWN':
                result.update(status='UNKNOWN', reason='ROLLBACK_RECONCILE_EFFECT_ONLY')
        return result

    # One bounded, short-lived worker pool; no daemon, queue service, timer or
    # alternate writer. Resource overlap is serialized by the plan itself.
    with ThreadPoolExecutor(max_workers=max_workers) as pool:
        for wave in plan['execution_order']:
            futures = {key: pool.submit(run, by_id[key]) for key in wave}
            wave_results = {key: future.result() for key, future in futures.items()}
            results.update(wave_results)
    for key in plan['unresolved']:
        results[key] = dict(next(row for row in plan['items'] if row['id'] == key),
                            status='NOT_RUN', reason='UNRESOLVED_DEPENDENCY',
                            actual_result=None, path_retest='NOT_RUN',
                            rollback={'method': by_id[key].get('rollback_ref', 'UNKNOWN'),
                                      'status': 'NOT_RUN'}, chain_retest='NOT_RUN')
    chain = {'status': 'NOT_RUN'}
    if all(row['status'] == 'PASSED' for row in results.values()) and results:
        if chain_retest is not None:
            chain = call(chain_retest)
    for row in results.values():
        row['chain_retest'] = chain['status']
    return {'plan': plan, 'items': [results[item['id']] for item in items],
            'chain_retest': chain,
            'overall': 'PASSED' if chain['status'] == 'PASSED' else 'NOT_ACCEPTED'}
