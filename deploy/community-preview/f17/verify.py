"""F-17 V1 intake only: no source mutation, network, private upload key or upload calls."""
import hashlib
import hmac
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[3]
PROFILE = Path(__file__).with_name("profile.json")
MANIFEST = "F-PREPARED-MANIFEST.json"
APP_RE = re.compile(r"wx[0-9a-f]{16}")
SOURCE_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*(?:/[A-Za-z0-9][A-Za-z0-9._-]*)*")


class Blocked(Exception):
    pass


def demand(ok, code):
    if not ok:
        raise Blocked(code)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def app_matches(value, pin):
    return isinstance(value, str) and bool(APP_RE.fullmatch(value)) and hmac.compare_digest(
        sha(value.encode("ascii")), pin
    )


def profile():
    p = json.loads(PROFILE.read_bytes())
    demand(
        p["profile"] == "f-0130-uk-candidate" and p["version"] == "0.13.0"
        and p["operation"] == "verify-only" and p["uploadEnabled"] is False
        and p["baseUrl"] == "https://uk.wenwenwenyiyiyi.work/community-f-0130"
        and p["healthUrl"] == p["baseUrl"] + "/community/health"
        and p["sourceCount"] == 60 and p["archiveSize"] == 548587
        and p["archiveName"] == "F-0.13.0-isolated-staged-review.zip"
        and p["existingAppReference"] == "WECHAT_MINIPROGRAM_APPID"
        and p["existingUploadKeyReference"] == "WECHAT_MINIPROGRAM_PRIVATE_KEY"
        and p["originalUploader"] == "scripts/community_mini_preview.cjs",
        "F17_PROFILE_WRONG"
    )
    digest = subprocess.check_output(
        ["git", "hash-object", "--", str(ROOT / p["originalUploader"])], cwd=ROOT, text=True
    ).strip()
    demand(digest == p["originalUploaderBlob"], "F17_ORIGINAL_V1_UPLOADER_CHANGED")
    return p


def archive_bytes(p, configured):
    demand(bool(configured), "F17_ORIGINAL_ARTIFACT_REF_UNSET")
    path = Path(configured)
    demand(path.is_absolute() and path.name == p["archiveName"], "F17_ORIGINAL_ARTIFACT_REF_INVALID")
    try:
        with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as source:
            st = os.fstat(source.fileno())
            demand(stat.S_ISREG(st.st_mode) and st.st_size == p["archiveSize"], "F17_ORIGINAL_ARTIFACT_SIZE")
            raw = source.read(p["archiveSize"] + 1)
    except OSError:
        raise Blocked("F17_ORIGINAL_ARTIFACT_UNREADABLE") from None
    demand(len(raw) == p["archiveSize"] and sha(raw) == p["archiveSha256"], "F17_ORIGINAL_ARTIFACT_SHA")
    return raw


def verify_archive(p, raw):
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        members = [i for i in z.infolist() if not i.is_dir()]
        names = [i.filename for i in members]
        demand(len(names) == len(set(names)) == p["sourceCount"] + 1, "F17_MEMBER_SET")
        manifests = [n for n in names if PurePosixPath(n).name == MANIFEST]
        demand(len(manifests) == 1, "F17_MANIFEST_MISSING")
        manifest_path = manifests[0]
        prefix = manifest_path[:-len(MANIFEST)] + "source/"
        data = z.read(manifest_path)
        demand(sha(data) == p["manifestSha256"], "F17_MANIFEST_SHA")
        m = json.loads(data)
        files, b = m["files"], m["profile"]
        demand(len(files) == m["file_count"] == p["sourceCount"], "F17_MANIFEST_COUNT")
        demand(
            b["id"] == p["profile"] and b["version"] == p["version"]
            and b["base_url"] == p["baseUrl"] and b["upload_allowed"] is False
            and b["payment_enabled"] is False and b["backend_readiness_verified"] is False
            and app_matches(b["app_id"], p["expectedAppIdSha256"]),
            "F17_ARCHIVE_PROFILE_MISMATCH"
        )
        demand(set(names) == {manifest_path} | {prefix + n for n in files}, "F17_MEMBER_SET")
        for n, wanted in files.items():
            demand(bool(SOURCE_RE.fullmatch(n)) and not {"..", "."}.intersection(n.split("/")), "F17_SOURCE_PATH")
            demand(sha(z.read(prefix + n)) == wanted, "F17_SOURCE_SHA")
        config = json.loads(z.read(prefix + "project.config.json"))
        demand(config.get("miniprogramRoot") == "./" and config.get("compileType") == "miniprogram"
               and app_matches(config.get("appid"), p["expectedAppIdSha256"]), "F17_PROJECT_CONFIG")
        demand(z.testzip() is None, "F17_ARCHIVE_CRC")


def main():
    receipt_path = Path(os.environ["F17_RECEIPT"]).resolve()
    receipt = {
        "scope": "F17_VERIFY_ONLY", "fixed_version": "0.13.0",
        "control_sha": os.environ.get("GITHUB_SHA"),
        "run_id": os.environ.get("GITHUB_RUN_ID"),
        "run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT"),
        "app_id_match": "NOT_RUN",
        "archive_import": "NOT_RUN", "verified_source_count": 0,
        "uploads": 0, "upload_enabled": False
    }
    status = 2
    try:
        p = profile()
        # The workflow only supplies the existing AppID reference, never the upload key.
        supplied = os.environ.pop("WECHAT_MINIPROGRAM_APPID", "")
        match = app_matches(supplied, p["expectedAppIdSha256"])
        del supplied
        receipt["app_id_match"] = "PASS" if match else "FAIL"
        print("F17_CI_APPID_MATCH=" + receipt["app_id_match"])
        demand(match, "F17_CI_APPID_CHECK_FAILED")
        raw = archive_bytes(p, os.environ.get("F17_ORIGINAL_ARCHIVE_PATH", ""))
        verify_archive(p, raw)
        receipt.update(archive_import="PASS", verified_source_count=60,
                       archive_sha256=p["archiveSha256"], manifest_sha256=p["manifestSha256"])
        receipt["status"] = "F17_IMPORT_VERIFIED_UPLOAD_NOT_ENABLED"
        status = 0
    except Blocked as exc:
        receipt["status"] = str(exc)
    except Exception:
        # Important: exception values/paths might include inputs; never print them.
        receipt["status"] = "F17_UNEXPECTED_PREFLIGHT_FAILURE"
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
    print(receipt["status"])
    return status


if __name__ == "__main__":
    sys.exit(main())
