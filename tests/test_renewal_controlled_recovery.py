"""Delta tests for the controlled renewal intake/recovery contract (2026-11-29).

Covers exactly the six checkpoint deltas and nothing else:
  1. real CLI controlled issuance intake (custody write + canonical commit),
  2. same-ticket replay idempotence,
  3. in-transaction custody replacement rejected with zero updates,
  4. crash after the custody write and before the DB commit -> resume with the
     SAME persisted ticket; a different second ticket is refused, never re-signed,
  5. deterministic failure after the custody write -> controlled restore,
  6. lost response after the DB commit -> UNKNOWN reconciled on the original
     ticket via status/journal, no second signature.
Synthetic identities and 0600 files only; nothing here is live issuance proof.
"""
import contextlib
import io
import json
import os
import time
import unittest
from pathlib import Path

import copy
import time
from task_supervisor import canonical
import task_center_first_claim as tcf
from task_center_first_claim import FirstClaimAssembly, main
from task_center_mcp_development import DevelopmentHost, load_host
import test_mcp_canonical_claim_http as fixture

class ControlledRenewalRecoveryTests(unittest.TestCase):
    """Reuses the author fixture shape; file-backed custody for the real CLI."""
    def setUp(self):
        self.f=fixture.ClaimHTTPTests();self.f.setUp();self.addCleanup(self.f.tearDown)
        self.f.s.db.execute("DELETE FROM events WHERE kind='DEVELOPMENT_CONTRACT'");self.f.s.db.commit()
        rows=copy.deepcopy(self.f.host.bindings)
        for policy in self.f.contract["trusted_reviewers"]:
            b=dict(rows[0],principal_id=policy["subject"],role_id=policy["subject"],phase="REVIEWER",
                review_kind=policy["role"],authority_identity={k:policy[k] for k in ("issuer","subject")},
                actions=["task_development_review","task_development_status"],executor_profile=None)
            rows.append(b)
        self.host=DevelopmentHost(rows,contract_provider=lambda task:self.f.contract,native_source_provider=lambda *args:None)
        self.host.claim_host=self.f.host
        from cryptography.hazmat.primitives import serialization
        def file(name, raw):
            p = self.f.root / name
            p.write_bytes(raw)
            p.chmod(0o600)
            return str(p)
        self.public = file("owner-c.pem", self.f.private.public_key().public_bytes(
            serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo))
        self.custody_file = file("custody-c.json", json.dumps(
            {"demo-b": {"tenant_id": "tenant-a", "principal_id": "developer",
                        "project_id": "project-mcp", "custody": self.f.custody}}).encode())
        self.contract_file = file("contract-c.json", json.dumps({"demo-b": self.f.contract}).encode())
        self.cfg = file("development-c.json", json.dumps(dict(
            schema_version=1, enabled=True, bindings=self.host.bindings,
            review_keyring_file=None, writer_context_file=None,
            native_source_file=file("native-c.json", b"{}"),
            contract_file=self.contract_file,
            claim_registration=dict(owner_public_key_file=self.public,
                                     custody_file=self.custody_file))).encode())
        self.key_file = file("authority-c", fixture.KEY)
        self.assembly = FirstClaimAssembly(load_host(self.cfg, db_path=self.f.path))
        self.journal = self.custody_file + ".renewal-journal"
    def sign_renewal(self,valid_until):
        import base64,hashlib
        from development_authority import canonical_bytes
        grant=dict(issuer='owner-auth',subject='test-executor',
            developer=self.f.contract['developer'],
            contract_sha256=hashlib.sha256(canonical_bytes(self.f.contract)).hexdigest(),
            valid_until=valid_until)
        grant['signature']=base64.b64encode(self.f.private.sign(canonical_bytes(grant))).decode()
        return grant
    def expire(self):
        self.f.s.db.execute("UPDATE tasks SET authority_valid_until=? WHERE task_id=?",
            (time.time()-60,'demo-b'));self.f.s.db.commit()
        self.f.s.db.execute('UPDATE resource_claims SET updated_at=? WHERE task_id=?',
            (time.time()-60,'demo-b'));self.f.s.db.commit()
    def count(self,kind):
        return self.f.s.db.execute("SELECT count(*) FROM events WHERE kind=?",(kind,)).fetchone()[0]
    def cli(self, action, *extra):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = main(["--db", self.f.path, "--mcp-development-config-file", self.cfg,
                       "--authority-key-file", self.key_file, "--task-id", "demo-b",
                       "--action", action] + list(extra))
        self.assertEqual(rc, 0)
        return json.loads(out.getvalue())

    def issued(self, grant, name):
        p = Path(self.f.root) / name
        p.write_bytes(json.dumps(grant).encode())
        p.chmod(0o600)
        return str(p)

    def custody_doc(self):
        return json.loads(Path(self.custody_file).read_text())

    def deadline(self):
        return self.f.s._task("demo-b")["authority_valid_until"]

    def prepared(self, term=86400):
        self.assembly.run(self.f.path, fixture.KEY, "demo-b", "register")
        self.assembly.run(self.f.path, fixture.KEY, "demo-b", "claim")
        self.expire()
        grant = self.sign_renewal(time.time() + term)
        return grant

    # (1) + status reconciliation fields
    def test_cli_controlled_renew_writes_custody_and_canonical_consistently(self):
        grant = self.prepared()
        old = self.custody_doc()["demo-b"]["custody"]
        gf = self.issued(grant, "g1.json")
        result = self.cli("renew", "--custody-file", self.custody_file,
                          "--issued-grant-file", gf)
        self.assertFalse(result["duplicate"])
        self.assertTrue(result["custody_updated"])
        self.assertEqual(result["authority_valid_until"], grant["valid_until"])
        self.assertEqual(self.deadline(), grant["valid_until"])
        new = self.custody_doc()["demo-b"]["custody"]
        self.assertEqual(new["owner_grant"], grant)
        self.assertEqual(new["valid_until"], grant["valid_until"])
        for k in ("caller", "developer_credential", "lock_root"):
            self.assertEqual(new[k], old[k])  # other fields preserved exactly
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)
        journal = json.loads(Path(self.journal).read_text())
        self.assertEqual(journal["phase"], "canonical_committed")
        self.assertTrue(journal["op_ref"].startswith("renewal-op-"))
        self.assertEqual(journal["previous_valid_until"], old["valid_until"])
        # unblocked writer on the unchanged generation
        task = self.f.s._task("demo-b")
        ticket = self.f.s._authority_ticket(task)
        row, _ = self.f.s._validate_writer_locked(ticket, old["caller"],
                                                  task["authority_lock_provider_id"])
        self.assertEqual(row["authority_valid_until"], grant["valid_until"])
        self.f.s.db.commit()  # release the fixture read txn before next CLI open
        # (3c) read-only status: canonical deadline + safe summary + booleans
        status = self.cli("status", "--custody-file", self.custody_file)
        self.assertEqual(status["authority_valid_until"], grant["valid_until"])
        self.assertEqual(status["renewal_count"], 1)
        self.assertEqual(status["renewal_event_sha256"],
                         result["renewal_event_sha256"])
        self.assertTrue(status["grant_signature_verified"])
        self.assertTrue(status["renewal_ticket_matches_custody"])
        self.assertTrue(status["renewal_deadline_matches_canonical"])
        self.assertTrue(status["custody_outer_deadline_matches_grant"])
        self.assertEqual(status["renewal_journal_phase"], "canonical_committed")
        blob = json.dumps(status)
        self.assertNotIn("owner_grant", blob)          # safe summary: refs and
        self.assertNotIn(grant["signature"], blob)     # booleans only, never
        self.assertNotIn("developer_credential", blob) # grant bodies/secrets

    # (2)
    def test_controlled_renew_same_ticket_replay_is_idempotent(self):
        grant = self.prepared()
        gf = self.issued(grant, "g2.json")
        first = self.cli("renew", "--custody-file", self.custody_file,
                         "--issued-grant-file", gf)
        before_bytes = Path(self.custody_file).read_bytes()
        again = self.cli("renew", "--custody-file", self.custody_file,
                         "--issued-grant-file", gf)
        self.assertTrue(again["duplicate"])
        self.assertEqual(again["authority_valid_until"], first["authority_valid_until"])
        self.assertEqual(again["renewal_event_sha256"], first["renewal_event_sha256"])
        self.assertEqual(Path(self.custody_file).read_bytes(), before_bytes)
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)

    # (3)
    def test_in_transaction_custody_replacement_yields_zero_updates(self):
        # direct renewal entry (custodian pre-replaced the file/in-memory view):
        # a SECOND, also legitimately signed ticket swapped inside the
        # transaction must not let the first captured ticket commit.
        self.assembly.run(self.f.path, fixture.KEY, "demo-b", "register")
        self.assembly.run(self.f.path, fixture.KEY, "demo-b", "claim")
        self.expire()
        self.f.s.db.commit()
        one = self.sign_renewal(time.time() + 86400)
        two = self.sign_renewal(time.time() + 86400 + 30)
        doc = self.custody_doc()
        doc["demo-b"]["custody"]["owner_grant"] = one
        doc["demo-b"]["custody"]["valid_until"] = one["valid_until"]
        Path(self.custody_file).write_bytes(json.dumps(doc).encode())
        Path(self.custody_file).chmod(0o600)
        calls = []
        real = self.assembly.claim.custody_provider
        self.addCleanup(setattr, self.assembly.claim, "custody_provider", real)
        def provider(identity, task):
            calls.append(1)
            if len(calls) == 2:
                swapped = json.loads(Path(self.custody_file).read_text())
                swapped["demo-b"]["custody"]["owner_grant"] = two
                swapped["demo-b"]["custody"]["valid_until"] = two["valid_until"]
                Path(self.custody_file).write_bytes(json.dumps(swapped).encode())
                Path(self.custody_file).chmod(0o600)
            return real(identity, task)
        self.assembly.claim.custody_provider = provider
        before = self.deadline()
        with self.assertRaisesRegex(ValueError, "REGISTRATION_CUSTODY_CHANGED"):
            self.assembly.run(self.f.path, fixture.KEY, "demo-b", "renew")
        self.assertGreaterEqual(len(calls), 2)
        self.assertEqual(self.deadline(), before)          # zero canonical update
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 0)  # zero events
        # after the swap settles, the live ticket itself renews cleanly, once
        ok = self.assembly.run(self.f.path, fixture.KEY, "demo-b", "renew")
        self.assertFalse(ok["duplicate"])
        self.assertEqual(ok["authority_valid_until"], two["valid_until"])
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)

    # (4)
    def test_crash_after_custody_write_recovers_same_ticket_refuses_second(self):
        grant = self.prepared()
        gf = self.issued(grant, "g4.json")
        other = self.sign_renewal(time.time() + 90000)
        of = self.issued(other, "g4b.json")
        real = tcf.Supervisor.renew_development_authority
        self.addCleanup(setattr, tcf.Supervisor, "renew_development_authority", real)
        def dying(self_s, *a, **k):
            raise RuntimeError("SYNTHETIC_PROCESS_DEATH_BEFORE_DB")
        tcf.Supervisor.renew_development_authority = dying
        with self.assertRaisesRegex(RuntimeError, "SYNTHETIC_PROCESS_DEATH_BEFORE_DB"):
            self.cli("renew", "--custody-file", self.custody_file,
                     "--issued-grant-file", gf)
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 0)
        journal = json.loads(Path(self.journal).read_text())
        self.assertEqual(journal["phase"], "custody_written")
        self.assertEqual(self.custody_doc()["demo-b"]["custody"]["owner_grant"], grant)
        # a different second ticket while unresolved: refused, zero changes
        with self.assertRaisesRegex(ValueError, "RENEWAL_PENDING_GRANT_MISMATCH"):
            self.cli("renew", "--custody-file", self.custody_file,
                     "--issued-grant-file", of)
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 0)
        self.assertEqual(self.custody_doc()["demo-b"]["custody"]["owner_grant"], grant)
        self.assertEqual(self.deadline(), journal["canonical_before"]["authority_valid_until"])
        # reconciliation replays the ORIGINAL ticket only: no re-signing
        tcf.Supervisor.renew_development_authority = real
        result = self.cli("renew", "--custody-file", self.custody_file,
                          "--issued-grant-file", gf)
        self.assertFalse(result["duplicate"])
        self.assertEqual(self.deadline(), grant["valid_until"])
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)
        self.assertEqual(json.loads(Path(self.journal).read_text())["phase"],
                         "canonical_committed")

    # (5)
    def test_deterministic_rejection_after_custody_write_restores_original(self):
        grant = self.prepared()
        # deterministic canonical rejection raised after the custody write:
        # the controlled branch must restore the ORIGINAL stored ticket.
        real = tcf.Supervisor.renew_development_authority
        self.addCleanup(setattr, tcf.Supervisor, "renew_development_authority", real)
        def reject(self_s, *a, **k):
            raise ValueError("RENEWAL_SAME_VALID_GENERATION_REQUIRED")
        tcf.Supervisor.renew_development_authority = reject
        gf = self.issued(grant, "g5.json")
        before_bytes = Path(self.custody_file).read_bytes()
        before = self.deadline()
        with self.assertRaisesRegex(ValueError, "RENEWAL_SAME_VALID_GENERATION_REQUIRED"):
            self.cli("renew", "--custody-file", self.custody_file,
                     "--issued-grant-file", gf)
        self.assertEqual(json.loads(Path(self.custody_file).read_text()),
                         json.loads(before_bytes))  # controlled restore of the
                                                   # ORIGINAL stored ticket
        self.assertEqual(self.deadline(), before)
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 0)
        journal = json.loads(Path(self.journal).read_text())
        self.assertEqual(journal["phase"], "rolled_back")
        self.assertEqual(journal["failure"], "RENEWAL_SAME_VALID_GENERATION_REQUIRED")

    # (6)
    def test_lost_response_after_db_commit_is_reconciled_without_reissue(self):
        grant = self.prepared()
        gf = self.issued(grant, "g6.json")
        real = tcf._atomic_write_json
        self.addCleanup(setattr, tcf, "_atomic_write_json", real)
        def crashing(path, payload):
            if payload.get("phase") == "canonical_committed":
                raise OSError("SYNTHETIC_LOST_RESPONSE_AFTER_COMMIT")
            return real(path, payload)
        tcf._atomic_write_json = crashing
        with self.assertRaises(OSError):
            self.cli("renew", "--custody-file", self.custody_file,
                     "--issued-grant-file", gf)
        tcf._atomic_write_json = real
        # DB really committed; journal still says custody_written (UNKNOWN)
        self.assertEqual(self.deadline(), grant["valid_until"])
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)
        self.assertEqual(json.loads(Path(self.journal).read_text())["phase"],
                         "custody_written")
        status = self.cli("status", "--custody-file", self.custody_file)
        self.assertTrue(status["renewal_deadline_matches_canonical"])
        self.assertTrue(status["renewal_ticket_matches_custody"])
        self.assertEqual(status["renewal_journal_phase"], "custody_written")
        # a second, different ticket for the same window is refused
        other = self.sign_renewal(time.time() + 90000)
        with self.assertRaisesRegex(ValueError, "RENEWAL_PENDING_GRANT_MISMATCH"):
            self.cli("renew", "--custody-file", self.custody_file,
                     "--issued-grant-file", self.issued(other, "g6b.json"))
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)
        # the same ticket reconciles: duplicate, no new event, journal finalized
        again = self.cli("renew", "--custody-file", self.custody_file,
                         "--issued-grant-file", gf)
        self.assertTrue(again["duplicate"])
        self.assertTrue(again["reconciled_from_journal"])
        self.assertEqual(self.count("AUTHORITY_RENEWAL"), 1)
        self.assertEqual(json.loads(Path(self.journal).read_text())["phase"],
                         "canonical_committed")


if __name__ == "__main__":
    unittest.main(verbosity=2)
