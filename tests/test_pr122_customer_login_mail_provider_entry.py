"""Necessary delta tests for the login-scope mail_provider_config preparation entry.

Synthetic only: no provider, network, subprocess, production path, or real
secret. A passing preparation remains NOT_INSTALLABLE. The reviewed identity
extension and CLI prompt sequence are deliberately unchanged (contract first);
only the protected-path binding field is newly accepted here.
"""
from __future__ import annotations

import base64
import copy
import importlib.util
import io
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "pr122_offline_login_config_under_test", ROOT / "tools/pr122_login_config_prepare.py")
prepare = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(prepare)

PROFILE = "OFFICIAL_LOGIN_ONLY_V1"
INITIAL = "FIRST_LOGIN_ONLY_V1"
INITIAL_HOST = "iZvt5t8tlrm8oiZ"
SYNTHETIC_PASSWORD = "synthetic-SMTP-password-DO-NOT-USE-6728"


def encoded(byte: int) -> str:
    return base64.b64encode(bytes([byte]) * 32).decode("ascii")


def fixture() -> dict:
    # Same synthetic shapes as the reviewed prepare suite; never real material.
    return {
        "deployment_profile": PROFILE,
        "keys": {"synthetic-key-id-6728": encoded(17)},
        "active_key": "synthetic-key-id-6728",
        "providers": {"smtp": {"host": "smtp.synthetic-example.invalid", "port": 587,
                    "tls_mode": "starttls", "username": "synthetic-login@synthetic-example.invalid",
                    "sender": "synthetic-sender@synthetic-example.invalid",
                    "password": SYNTHETIC_PASSWORD}},
        "backup_key": encoded(29), "backup_key_ref": "synthetic-backup-ref-6728",
        "authority_verify_key": encoded(41)}


def first_fixture() -> dict:
    value = {k: v for k, v in fixture().items() if k != "authority_verify_key"}
    value["initialization_mode"] = INITIAL
    return value


def initial_assessment():
    observation = {"target": INITIAL_HOST, "observed_unix": 100000,
                   "subject": "CANONICAL_IDENTITY_INVENTORY",
                   "synthetic_source_note": "NOT_TARGET_EVIDENCE"}
    assessment = {"schema": 1, "target": INITIAL_HOST, "deployment_profile": PROFILE,
                  "initialization_mode": INITIAL, "manifest_sha256": "a" * 64,
                  "target_state": "ABSENT",
                  "identity_decision": "NO_EXISTING_AUTHORITATIVE_IDENTITY",
                  "observation_ref": "/var/lib/xuanjun-customer-preflight/synthetic-observation.json",
                  "observation_sha256": prepare.digest(prepare.canonical(observation)),
                  "observed_unix": 100000}
    return assessment, observation


def interactive_values():
    value = fixture()
    smtp = value["providers"]["smtp"]
    data_key = value["keys"][value["active_key"]]
    return [value["active_key"], data_key, data_key,
            value["backup_key"], value["backup_key"], value["backup_key_ref"],
            value["authority_verify_key"], value["authority_verify_key"],
            smtp["host"], str(smtp["port"]), smtp["tls_mode"],
            smtp["username"], smtp["sender"], smtp["password"], smtp["password"]]


class TTY(io.StringIO):
    def isatty(self):
        return True


MAIL_PATH = "/etc/xuanjun-customer-center/mail-providers.json"


def with_mail(source):
    value = copy.deepcopy(source)
    value["mail_provider_config"] = MAIL_PATH
    return value


def config_error(callable_, *args, **kwargs):
    try:
        callable_(*args, **kwargs)
    except prepare.ConfigError as error:
        return error
    raise AssertionError("expected ConfigError")


class DerivePairEntry(unittest.TestCase):
    def test_absent_field_keeps_the_original_four_field_runtime(self):
        admin, runtime = prepare.derive_pair(fixture())
        self.assertEqual(set(runtime), {"deployment_profile", "keys", "active_key", "providers"})
        self.assertNotIn("mail_provider_config", admin)

    def test_path_string_is_carried_and_projected_unchanged(self):
        for source in (fixture(), first_fixture()):
            with self.subTest(form="initial" if "initialization_mode" in source else "existing"):
                admin, runtime = prepare.derive_pair(with_mail(source))
                self.assertEqual(admin["mail_provider_config"], MAIL_PATH)
                self.assertEqual(runtime["mail_provider_config"], MAIL_PATH)
                self.assertIs(prepare.validate_pair(admin, runtime), True)
                report = prepare.redacted_report(admin, runtime)
                self.assertEqual(report["production"], "NOT_INSTALLABLE")
                self.assertNotIn(MAIL_PATH, base64.b64encode(
                    prepare.canonical(report)).decode())  # report never echoes the field

    def test_only_the_original_unknown_fields_stay_rejected(self):
        for source, extra in ((fixture(), "identity_authorization"), (fixture(), "providers2"),
                              (first_fixture(), "authority_verify_key")):
            with self.subTest(extra=extra):
                self.assertEqual(config_error(
                    prepare.derive_pair, dict(source, **{extra: {"synthetic": True}})).code,
                    "ADMIN_SCHEMA")
        # runtime that drops or invents the projected field fails the exact pair
        admin, runtime = prepare.derive_pair(with_mail(fixture()))
        self.assertEqual(config_error(prepare.validate_pair, admin,
                                      {k: v for k, v in runtime.items()
                                       if k != "mail_provider_config"}).code, "RUNTIME_SCHEMA")

    def test_path_shape_rejects_without_touching_the_filesystem(self):
        for bad in ("mail-providers.json", "//etc/x.json", "/etc/../etc/x.json",
                    "/etc//x.json", "/etc/x.json/", "/etc\x00/x.json",
                    "/etc/" + "a" * 4096, 86, None, True):
            with self.subTest(bad=repr(bad)[:60]):
                source = dict(fixture(), mail_provider_config=bad)
                self.assertEqual(config_error(prepare.derive_pair, source).code, "PATH_POLICY")


class InitialEntry(unittest.TestCase):
    def setUp(self):
        self.assessment, self.observation = initial_assessment()
        self.options = {"manifest_sha256": "a" * 64, "now": 100001,
                        "key_id": "synthetic-initial-key",
                        "backup_key_ref": "synthetic-planned-custody",
                        "smtp": copy.deepcopy(fixture()["providers"]["smtp"])}

    def generate(self, **overrides):
        entropy = Mock(side_effect=[b"D" * 32, b"B" * 32])
        admin, runtime = prepare.prepare_initial_pair(
            self.assessment, prepare.canonical(self.observation),
            **{**self.options, **overrides}, entropy_source=entropy)
        return admin, runtime

    def test_default_call_is_byte_identical_to_the_reviewed_shape(self):
        admin, runtime = self.generate()
        self.assertEqual(set(runtime), {"deployment_profile", "keys", "active_key", "providers"})

    def test_mail_entry_freezes_before_entropy_and_carries_after(self):
        admin, runtime = self.generate(mail_provider_config=MAIL_PATH)
        self.assertEqual(admin["mail_provider_config"], MAIL_PATH)
        self.assertEqual(runtime["mail_provider_config"], MAIL_PATH)
        self.assertIs(prepare.validate_pair(admin, runtime), True)
        for bad in ("relative.json", "/etc/../etc/x.json"):
            entropy = Mock()
            with self.subTest(bad=bad):
                self.assertEqual(config_error(
                    prepare.prepare_initial_pair, self.assessment,
                    prepare.canonical(self.observation),
                    **self.options, mail_provider_config=bad, entropy_source=entropy).code,
                    "PATH_POLICY")
                entropy.assert_not_called()


class CliSurfaceUnchanged(unittest.TestCase):
    def test_collect_interactive_prompt_sequence_is_not_extended(self):
        import getpass
        import io
        output, errors = TTY(), io.StringIO()
        with patch.object(prepare.sys, "stdin", TTY()), \
             patch.object(prepare.sys, "stdout", output), \
             patch.object(prepare.sys, "stderr", errors), \
             patch.object(getpass, "getpass", side_effect=interactive_values()) as get_secret, \
             patch("builtins.input", side_effect=AssertionError("Visible input is forbidden")):
            admin, runtime = prepare.collect_interactive()
        self.assertEqual(admin, fixture())
        self.assertEqual(get_secret.call_count, len(interactive_values()))
        self.assertNotIn("mail_provider_config", admin)


if __name__ == "__main__":
    unittest.main()
