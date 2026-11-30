# F4: scoped signed first-registration assembly

This is a callable project-local path through the original Ed25519 registration protocol and Supervisor/Fence, NOT a username/password SSO, Node delegation, browser session, OAuth scope or admin-role issuer. Existing HTTP/MCP identity behavior is unchanged.

## Exact inputs to be provided by lawful holders
Use the existing protected DevelopmentHost configuration selected by --mcp-development-config-file (same owned0600/bounded file checks; no new config schema):

- contract_file: existing JSON map keyed by original task id. Contract fields: task_id, spec_sha256, checkpoint_sha256, target_repository, target_base_sha, entry, developer={issuer,subject}, allowed_files, trusted_reviewers=[{issuer,subject,key_id,role}, ...]. Copy task/spec/checkpoint/entry from original canonical source, not a new task or the later SPEC draft. Two distinct QA/SECURITY reviewer identities/keys remain required. Never fill principal UNBOUND with an invented name.
- bindings: original validated DevelopmentHost rows, with task/spec/checkpoint/contract_sha256 pins and real tenant_id, project_id, principal_id, role_id/role_version, phase/review_kind, authority_identity, actions/candidate_root/executor_profile. Exactly one EXECUTOR identity maps the signed developer; reviewer mapping remains exact. This module issues no roles or model assignments. Native mode retains native_source_file/provider configuration; it does not fetch a candidate during registration.
- claim_registration.owner_public_key_file: an existing legitimately pinned Owner Ed25519 public key PEM. This public-key reference is a trust anchor, not proof that a new local key is authorized. Key selection must be supported by the original task Owner/custody facts. No private key is read/generated/copied by this module.
- claim_registration.custody_file: existing JSON map task_id -> {tenant_id,principal_id,project_id,custody}.
- custody exact fields: owner_grant, developer_credential, caller, lock_root, valid_until.
- owner_grant exact signed fields: issuer=owner-auth, subject=original canonical task.owner, developer=exact contract.developer, contract_sha256, valid_until, signature. Signature is Base64 Ed25519 over canonical signed fields excluding signature, exactly development_identity_adapter.verify_registration. An existing lawful signer supplies this original grant; do not generate a key or sign an example.
- developer_credential: original contract plus developer_identity equal to that signed developer. This is original first-registration evidence, not a general login credential.
- caller: existing trusted caller_id/run_id/session_id/gateway_id values, supplied by their original trusted host/custody source, not agent names, chat strings or generated ids. lock_root is the original canonical private lock directory; valid_until is the actual allowed writer period. This code rechecks protected custody consistency and signature validity, not the independent existence of a Node SDK run. If actual caller custody is unavailable, do not fabricate it.
- --authority-key-file: existing protected tenant context key used by the original GatewayKernel. It is neither a new key nor the Owner signing key.
- --db: existing legally FORMAL canonical authority for this SAME task. TEST_ONLY is rejected unchanged; no new DB/task or SQL profile promotion. Current deployed TEST_ONLY authority needs a separate lawful authority/data decision, not a flag passed to this script.

The named lawful signing-key holder is not identified by the delivered documents. owner-auth is a protocol label; canonical task.owner is a subject binding, not a proven human recipient. Installer must return the existing non-secret key/custody/owner-principal references from the original protected authority source; this module cannot name a person, grant authority or create missing facts.

## Actual command entry
Choose the existing Python environment with requirements-authority.lock cryptography==42.0.8. No service restart or new network listener is needed for this bounded action. Variables below are existing approved paths, never secret contents:

    PYTHONPATH="$RELEASE/scripts" "$PY" "$RELEASE/scripts/task_center_first_claim.py" --db "$CANONICAL_DB" --mcp-development-config-file "$PROTECTED_CONFIG" --authority-key-file "$PROTECTED_TENANT_KEY" --task-id tc-real-development-20261123-4d99c26f2b07 --action register

After successful canonical registration, use the exact same command with --action claim once. A lost/unknown response must be followed only by --action status; never blindly repeat claim. Status reports canonical attempt/lease/fence/epoch/state, not execution. Register duplicate handling is original canonical digest idempotency; a changed contract or non-READY task remains rejected.

## Actual authority boundary
FirstClaimAssembly.principal_mapper maps the result of the real signature verifier to exactly one existing host binding; it does not turn any JSON principal into an authenticated identity. Before registering, the signature subject is checked against the canonical task Owner, every digest against original task metadata and the host pins, and independent reviewer bindings are rechecked. Registration writes only that exact signed contract through the original Supervisor API. It does not give the signed Owner a general ModelControl admin context. The previous admin registration endpoint and its checks are retained.

Supervisor.register_development_contract now accepts an optional trusted in-process admission callback used here inside its existing BEGIN IMMEDIATE transaction before event admission. Claim re-verifies signed custody, role allowlist, dispatch preflight and start policy both before Fence and at the original storage-owner writer CAS. Caller/grant replacement cannot redirect an in-flight claim. No cross-runtime atomicity is claimed.

## Install and rollback
Runtime delta: scripts/task_center_first_claim.py (new), scripts/task_center_mcp_development.py (shared pinned content validator), scripts/task_supervisor.py (existing register transaction callback). Retain actual before manifest/hash backups and install only these necessary files after reviewing source/config dependencies. No service/unit/Gateway/profile/config/mini changes performed by developer. Roll back the files and stop using this entry; preserve any canonical contract/claim/events for reconciliation. Code rollback does not release a lease or undo data.

Tests use explicitly synthetic signed custody and isolated FORMAL fixture data. Their canonical RECEIVED is not this real task receiving work. Existing deployed runner12/12 and same-byte runtime tests are not rerun for F4. Production is blocked until real signed references, trusted caller and lawful FORMAL canonical authority are supplied; do not install TEST_ONLY evidence as identity.

## Lease renewal (Owner 2026-11-29 21:01 revision, original first ticket only)
The installed entry now accepts `--action renew` beside register/claim/status. It renews the SAME writer generation of the already-RECEIVED original ticket: identical task/subject/contract digest/attempt_id/lease_id/fence/epoch/caller/resources. It is not a claim, not a takeover, not a re-registration: no new attempt/lease/fence/epoch mint is reachable through this path, and revoked/terminal/unclaimed states are rejected (`RENEWAL_SAME_VALID_GENERATION_REQUIRED`). Manual DB edits and custody-only relabeling remain outside every supported path.

Protocol is unchanged: the same custodian (小维ed43, fixed grant_signer, confirmed role duty — no new issuer, key or scope) issues ONE new owner_grant through the ORIGINAL Ed25519 issuance system, same exact shape {issuer,subject,developer,contract_sha256,valid_until,signature}, same contract digest. The approved 24h term is computed AT ACTUAL ISSUANCE by that system (valid_until = real issued_at + 24h). The Owner-message receipt time and any development/fixture time must never be presented as the formal issued/effective epoch; the AUTHORITY_RENEWAL ledger event records the grant and the applied-at time separately, so issuance vs application stays auditable. The expired old grant is neither reusable nor re-verified as live; the new grant passes the unchanged verification (`AUTHENTICATED_OWNER_GRANT_REQUIRED`/`OWNER_GRANT_SIGNATURE_INVALID` semantics untouched).

Idempotence and anti-rolling: exactly one renewal is admitted per generation. Replaying the identical grant returns duplicate:true with zero further mutation; a second DIFFERENT grant for the same generation is rejected `AUTHORITY_RENEWAL_CONFLICT` — repeated requests can never stack another 24h. All checks and the guarded single-field CAS run inside one BEGIN IMMEDIATE transaction; any failure leaves no half update and reconciliation is `--action status` first, never a blind repeat.

    PYTHONPATH="$RELEASE/scripts" "$PY" "$RELEASE/scripts/task_center_first_claim.py" --db "$CANONICAL_DB" --mcp-development-config-file "$PROTECTED_CONFIG" --authority-key-file "$PROTECTED_TENANT_KEY" --task-id tc-real-development-20261123-4d99c26f2b07 --action renew

Unknown response → `--action status` once (reports state/attempt/lease/fence/epoch/authority_valid_until), reconcile, then decide; do not repeat renew speculatively. Renewal tests ship in tests/test_first_claim_assembly.py (generation-kept positive including writer unblock through the shipped expiry gate, replay idempotence, no-rolling, forged/expired/subject-drift rejection, pre-claim rejection, zero renewal events on failure). Fixture passes are not production issuance receipts; production issuance and apply remain 小维ed43's actions under the approved original ticket.

### Controlled renewal intake and recovery (2026-11-29 delta)
`--action renew` additionally accepts `--custody-file` plus `--issued-grant-file`
(the single already-signed 0600 grant). This seat still never signs: passing the
issued ticket drives, under the same-scope fence lock root and this generation's
exact canonical resource keys: (1) verifier-gated admission of the ticket BEFORE
any protected write; (2) a journalled durable custody update (owner_grant and the
outer valid_until set consistently to the ticket's deadline; caller/credential/
lock_root/identity fields preserved byte-for-field), fsynced with read-back; (3)
the canonical CAS renewal inside the same transaction with the claim path's
custody re-read comparison — a different ticket appearing mid-transaction aborts
with `REGISTRATION_CUSTODY_CHANGED` and zero events/zero canonical updates; (4)
explicit recovery branches in `<custody-file>.renewal-journal`: deterministic
pre-commit failure restores the ORIGINAL stored ticket (`rolled_back`), a crash
after the custody write resumes only with the SAME persisted ticket, and a lost
response after the DB commit reconciles to duplicate:true from the journal —
a second, different ticket while unresolved is refused
(`RENEWAL_PENDING_GRANT_MISMATCH`). No manual DB edit is ever part of recovery.

Read-only reconciliation output: `--action status --custody-file …` returns the
actual canonical `authority_valid_until`, the same-generation `renewal_count` and
`renewal_event_sha256`, the journal phase/op_ref, and the consistency booleans
`grant_signature_verified`, `renewal_ticket_matches_custody`,
`renewal_deadline_matches_canonical`, `custody_outer_deadline_matches_grant` —
references and booleans only, never grant bodies or secrets. Delta tests:
tests/test_renewal_controlled_recovery.py (six cases matching the six contract
points above; synthetic identities only).

## Worker-side autonomous claim-target discovery (2026-11-30 delta)
Closes the one remaining main-entry gap between signed registration and the
atomic claim: a bound worker holding only its OAuth token can now discover which
task ids its host-pinned EXECUTOR bindings cover, instead of needing the id
relayed out-of-band. One read-only MCP entry `task_claim_targets` (no arguments)
is added to the existing ClaimHost; each discovered id is read back through the
unchanged `task_claim_status` path, so a drifted binding fails discovery with the
same code its claim would raise. Listing grants nothing, claims nothing, touches
no custody/lease/fence/epoch/transport, and is not counted as a write in
WRITE_TOOLS or the dispatch contract classification. No new service, queue,
issuer, config field or identity is introduced: the entry reuses the same
protected claim_registration references (owner_public_key_file/custody_file) and
the same DevelopmentHost bindings already required for `task_claim`.

Chain now wired in source: register (original entry) -> worker query discovery
(tools/list + task_claim_targets over the authenticated /mcp seam) -> atomic
task_claim -> existing execution entry -> existing status/write-back reads.
Notification wake remains a platform-delivery fact for the host custodian; the
source does not fake a channel. Discovery being visible is still not proof that
a worker executed: `claim_is_execution=false` and `execution_started` semantics
are unchanged.

Runtime delta: scripts/task_center_mcp_claim.py (entry+schema+route handling),
scripts/task_center_mcp_dispatch_host.py (route tuple), tests/
test_mcp_claim_targets_discovery.py (5 synthetic-identity HTTP-seam cases).
Install/rollback: same protected-file process as F4 — back up exact before
hashes, install only these files, stop using the entry on rollback; no service,
config, DB, lease or remote change is part of this delta, and the previously
installed task_center_mcp_claim.py was byte-identical to source HEAD 6f0ac281.
