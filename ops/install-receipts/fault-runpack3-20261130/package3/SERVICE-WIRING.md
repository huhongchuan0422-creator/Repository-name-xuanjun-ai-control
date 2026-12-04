# SERVICE-WIRING (runpack3) — live-preserving merge: installed received-alert features kept, ONLY the fault delta layered

## Why round 3 exists (read 小维 CHECKPOINT 22:51 + both full diffs; directions verified)

Round-2 candidates (23315f42/09fd587 packaging) were built from branch
blobs and, when diffed against the ACTUAL live files, would have deleted
installed functionality: supervisor RECEIVED_ALERT_THRESHOLDS (180/300) +
received_alerts/received_alert_status/received_alert_delivery + the
due_outbox/outbox_result alert clauses; runtime tick(alerts_only=False),
the +180/+300 evaluation pass, the received_alerts report field, the
observer received_alerts/received_alert_state/received_alert_count
outputs and --alerts-only. Correctly not installed; this round supersedes
the candidates WITHOUT rewriting 23315f42/09fd587 history (new commit
6770a98e on top).

## live -> result (file SHA256, 小维 22:05:51 snapshot values; re-verify at install)

| file | live before | result (this package) | direction |
|---|---|---|---|
| scripts/task_supervisor_runtime.py | `ad4805b3a5482e71ef6288107d1cc68dd11ad725cb286eadfac7c8406000bf09` — **proven equal to repo blob `27af2d0:scripts/task_supervisor_runtime.py`** | `bda07b0b662d5d59b91a874b50506f667557a922062bbb295d967336f8445d24` | built FROM those exact live bytes; difflib check vs live base: 0 removed lines, additive fault block only (tick intake recovery + report key + observer fault path + honest docstring). alerts_only/--alerts-only/received_alerts/observer alert outputs verified present and tested. |
| scripts/task_supervisor.py | `4ede7b5bad86874858df42f81ab174da24aaac93bebe986d2f4b4a228a069f5f` | `b94430160906565219cba11160a5d839fbc0c77f0ef8fa249ab4e92381a03849` | additive merge: ALL live-only alert regions restored verbatim from their originating lineage commit `27af2d0` (constants, 3 methods incl. lookup re-arms, due_outbox RECEIVED_ALERT exclusions+EXISTS branches, outbox_result trusted-receipt guard) kept side-by-side with the fault hunks (due_outbox `fault-intake-pending` exclusion, outbox_result ticket+refs close branch). Live's own bytes beyond the two provided diffs are unreachable from this sandbox (/opt, gateway-exec and remote workspaces all blocked); 小维's planned pre-install DRY (`实际manifest前像复核`) must confirm the alert-region text against the real file — the functional contract is already proven here by the alert lineage's own 20-test suite passing against the merged supervisor. |
| scripts/fault_intake.py | ABSENT (confirmed) | `1bb9dc3dd2a715dbce504355584c55f7f5da75f3170b2c81106a276d9a2f6250` | ADD, unchanged since 6f0ac281. |
| scripts/task_supervisor_runtime_entry.py | `a4edfd98f4ac…bde6` (old surface) | `b9af62e9122b…` shipped | NOT installed on this host (小维: 本机不需要). Kept only for future verified-release-tree hosts. |

release-manifest.json for this tree: sha256 `51f48e428fc02fc7ecb9ed447ee58ceb6da6129863aaa60e97337a8876471185`.

## Activation semantics — honest, no invented gates (owner 23:03)

- The live service loop hook is already active (`--correction-observer-interval=300`,
  fresh /proc evidence in 小维 CHECKPOINT). Installation = replace the two
  payload files + one original TC service reload so the resident process
  imports the merged runtime. No unit, timer, cron, account, port, queue
  or config-field changes; no Gateway contact.
- **Register-only is NOT zero-write.** Once merged bytes load, the
  existing recovery passes scan the WHOLE ledger: any PRE-EXISTING
  canonical durable FAILED DEVELOPMENT_EXECUTION receipts without a
  ticket will get canonical fault tickets/markers/refs registered on the
  first natural passes (design behavior of slice E, read-only facts ->
  original register route). Executions are never replayed, origins never
  mutated, no claims/dispatches happen. No filter or second queue is
  added to hide or narrow that write surface; the existing-receipt
  recovery scope is handed to 父/小维 for activation-window confirmation
  exactly as stated in the CHECKPOINT.
- Do NOT restart or force passes just to watch `receipt_reconciled` go
  nonzero; the synthetic isolated chain tests already prove the wiring.

## Rollback boundary

Restore the two files to their live before-SHA256 (`ad4805b3…` /
`4ede7b5b…`, verified pre-images at install time) and delete
`scripts/fault_intake.py`; entry untouched. Reload the original service
once. Schema unchanged, no data migration existed to reverse; any fault
tickets/markers/refs already registered are canonical history and are
RETAINED (code revert != data revert). 小维's carrier keeps the existing
release/backup as always.

## Verification on the merged tree (minimal necessary; 37/90 reused)

**85/85 OK** (`result-runpack3-merge-85.log`): received_alert_supervision
20 (thresholds 179/180/299/300 boundaries, restart dedup, scan-ladder
isolation, alerts-only tick, observer due-alert read-only, delivery seam,
start/reclaim rebinding) + fault_intake_runtime_wiring 8 (release
fail-closed, verified-graph full chain receipt->tick->claim->writeback->
readback, observer loop closes gap, containment, no-ledger-creation) +
correction_observer 8 + task_supervisor_runtime 21 + fault_intake_delta
28. 92-full/formal27 records unchanged, not claimed.
