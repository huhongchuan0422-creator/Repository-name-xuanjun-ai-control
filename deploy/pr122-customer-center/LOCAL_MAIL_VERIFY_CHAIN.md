# LOCAL_ONLY mail effect/status → single drain → metadata readback (candidate runbook)

Scope: application-layer interfaces on the original startup chain
(`scripts/pr122_customer_ops.py`), building on the reviewed LOCAL_ONLY entry
(`fix/pr122-local-mail-sink-20261130` @ d9259aec). This file documents candidate
use only. It grants nothing: no install authority, no maintenance permission,
no production action, no listener, no send.

## Why (parent-verified gap)
The staging/install caller (run-staging side) could so far reach only
runtime/version: the mail application exposed no read-only effect/status probe
and no single composite call its one-shot flow could bind against. This delta
adds exactly:

- `local-mail-status` — read-only application effect/status probe. Reports the
  sink metadata snapshot, its read-only control join
  (`message_key/outcome/detail/outbox_status`), outbox status counts, an honest
  effect verdict (`NO_EFFECT_YET` / `LOCAL_PERSISTED` /
  `UNCERTAIN_RECONCILE_REQUIRED`), `network_delivery=false`,
  `effect_scope=LOCAL_PERSISTENCE_ONLY`, and `implementation_sha256` for
  `scripts/pr122_customer_ops.py` + `scripts/community_mail_delivery.py`
  (same digest-binding pattern the runtime stage verifies). Never re-executes an
  UNKNOWN effect; reports it for reconciliation over the original approved
  channel.
- `local-mail-verify` — one composite call of the agreed chain
  只读effect/status → 单次LOCAL_ONLY合成drain → metadata-only读回, returning
  per-step records (`status`, `drain`, `readback`). Exactly one drain per call.

No path source, gate model, provider set, hosted chain or production behavior
changed; all four pre-existing LOCAL_ONLY tests still pass unchanged.

## One-shot startup (synthetic, non-listening, executor-owned workspace)
Use the single-source config template
`deploy/pr122-customer-center/local-mail-entry.example.json`
(target = absolute `local_mail.root`/`local_mail.sink` inside an executor-owned
isolated workspace, never under `/var/lib/xuanjun-customer-center` or
`/etc/xuanjun-customer-center`; caller = the existing operator uid already
executing the CLI — this adapter references that existing identity only and
mints no new identity/issuer/signature/grant).

```
cd <repo-or-unpacked-tree>
PY=<py3.11 + cryptography==46.0.3 (repo-pinned wheel via PYTHONPATH is enough)>
WS=$(mktemp -d /tmp/email-d925-verify.XXXX)   # executor-owned; ≠ production paths
# write $WS/local.json from the template (replace root/sink, keep values synthetic)
PYTHONPATH=<libs>:. $PY -B -m scripts.pr122_customer_ops local-mail-status  --input $WS/local.json  # read-only, pre-effect
PYTHONPATH=<libs>:. $PY -B -m scripts.pr122_customer_ops local-mail-verify  --input $WS/local.json  # status→single drain→readback
PYTHONPATH=<libs>:. $PY -B -m scripts.pr122_customer_ops local-mail-status  --input $WS/local.json  # effect=LOCAL_PERSISTED, records==1
```

Expected honesty invariants: every response carries `network_delivery:false`; a
sink record is a local persistence proof, never a real-email receipt; a config
pointing at production paths exits non-zero
(`LOCAL_ONLY_PRODUCTION_PATH_FORBIDDEN`).

## Rollback
The chain writes only inside `$WS`: `rm -rf $WS` fully reverts. No service, no
listener, no system path is touched by status/verify (proven in the candidate
delivery evidence 05: zero filesystem state created by a pre-drain status call).

## What still needs the real install/maintenance authority (NOT granted by this code)
1. Installation-record linkage: binding `implementation_sha256` + package
   `manifest_sha256` + `source_commit` to the existing installation receipt and
   delivery-maintenance entries stays with the install authority that owns
   those existing records (原号待核; this delta does not create or claim them).
2. Run-staging caller integration: wiring a read-only status call into the
   staging flow (and keeping effect UNKNOWN → reconcile-never-rerun semantics)
   is a change on the installer side, outside this repo's writer scope.
3. Real hosted supplier receipt, E1/PROBE/SecretRef external items, push/CI and
   any 1441 instance instantiation: unchanged external items, untouched here.
4. Production install/drain/send actions: not authorized by anything in this
   candidate; the LOCAL_ONLY field can never enter the systemd runtime pair.
