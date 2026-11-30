"""Fault self-healing V1 intake as a component of the existing task center.

One discovery entry: a fault observed during debug/test/install/run is
registered as one canonical tasks row through the unchanged
Supervisor.register route. The ticket is linked to the origin task through
the existing parent_task_id column and to the origin attempt and the best
available version reference; sanitized evidence is carried as digests of the
caller-supplied evidence map only (raw logs never enter the canonical
payload). There is no second ledger, queue or center.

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


def _sha(value):
    return hashlib.sha256(canonical(value).encode()).hexdigest()


def fault_task_id(origin_task_id, origin_attempt_id, kind, evidence):
    """Deterministic fault id: the same observed event maps to one ticket."""
    return 'fault-' + _sha({'origin_task_id':origin_task_id,
        'origin_attempt_id':origin_attempt_id,'kind':kind,
        'evidence_sha256':_sha(evidence)})[:40]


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
    instruction content.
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
    if instruction_ref is not None:
        if not isinstance(instruction_ref,str) or not instruction_ref.strip():
            raise ValueError('FAULT_INSTRUCTION_REF_INVALID')
        spec['instruction_ref_sha256']=_sha({'instruction_ref':instruction_ref})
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
    existing = supervisor.db.execute(
        'SELECT * FROM tasks WHERE task_id=?',(fault_id,)).fetchone()
    if existing is not None:
        return _receipt(dict(existing),'EXISTING')
    try:
        supervisor.register(value,now=now)
    except sqlite3.IntegrityError:
        # Concurrent same-event intake: the original constraints already hold
        # the single row; read it back instead of writing a second ticket.
        return _receipt(supervisor._task(fault_id),'EXISTING')
    return _receipt(supervisor._task(fault_id),'CREATED')


def list_fault_tickets(supervisor, task_id):
    """Canonical read-back of every fault ticket attached to an origin task."""
    rows = supervisor.db.execute(
        'SELECT * FROM tasks WHERE parent_task_id=? AND stage=? '
        'ORDER BY created_at,task_id',(task_id,STAGE)).fetchall()
    return [_receipt(dict(row),'READBACK') for row in rows]
