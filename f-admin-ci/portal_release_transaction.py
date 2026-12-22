"""Apply one F portal release and roll back both code and process on failure."""
import hashlib
import json
import os
import stat
import tempfile
from pathlib import Path


def sha(data):
    return hashlib.sha256(data).hexdigest()


def write_atomic(path, data, uid, gid, mode):
    fd, temporary = tempfile.mkstemp(prefix=".f-portal-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            if hasattr(os, "fchown"):
                os.fchown(stream.fileno(), uid, gid)
            os.chmod(temporary, mode)
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


def socket_owner(socket, proc=Path("/proc")):
    rows = (proc / "net/unix").read_text().splitlines()[1:]
    inodes = set()
    for row in rows:
        fields = row.split(maxsplit=7)
        if len(fields) == 8 and fields[7] == str(socket) and fields[3] == "00010000":
            inodes.add(f"socket:[{fields[6]}]")
    if len(inodes) != 1:
        raise RuntimeError("EXPECTED_ONE_PORTAL_LISTENER")
    owners = set()
    for entry in proc.iterdir():
        if not entry.name.isdecimal():
            continue
        try:
            for fd in (entry / "fd").iterdir():
                try:
                    if os.readlink(fd) in inodes:
                        owners.add(int(entry.name))
                        break
                except FileNotFoundError:
                    continue
        except (FileNotFoundError, PermissionError, ProcessLookupError):
            continue
    if len(owners) != 1:
        raise RuntimeError("EXPECTED_ONE_PORTAL_OWNER")
    return owners.pop()


class Release:
    def __init__(self, root, names, manifest, backup):
        self.root = root.resolve(strict=True)
        self.rows = []
        self.backup = backup
        if set(names) != set(manifest) or not names:
            raise ValueError("RELEASE_SCOPE_MISMATCH")
        self.backup.mkdir(mode=0o700)
        for name in names:
            item = manifest[name]
            relative = Path(name)
            target = self.root / relative
            if relative.is_absolute() or ".." in relative.parts or target.resolve(strict=True) != target:
                raise ValueError("INVALID_PORTAL_ASSET")
            candidate = item["candidate"]
            original = target.read_bytes()
            meta = target.stat()
            if not stat.S_ISREG(meta.st_mode) or meta.st_nlink != 1:
                raise ValueError("INVALID_PORTAL_ASSET")
            if sha(original) != item["before"] or sha(candidate) != item["after"]:
                raise ValueError("PORTAL_ASSET_DIGEST_MISMATCH")
            old = self.backup / relative
            old.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            metadata = meta.st_uid, meta.st_gid, stat.S_IMODE(meta.st_mode)
            write_atomic(old, original, os.getuid(), os.getgid(), 0o600)
            self.rows.append((target, old, original, candidate, metadata))
        pins = {str(target.relative_to(self.root)): {"before": sha(original), "after": sha(candidate),
                                                    "uid": meta[0], "gid": meta[1], "mode": meta[2]}
                for target, _, original, candidate, meta in self.rows}
        write_atomic(self.backup / "manifest.json", json.dumps(pins, sort_keys=True).encode(),
                     os.getuid(), os.getgid(), 0o600)

    def apply(self, verify_old, signal_old, wait_old, start, stop_candidate, verify_candidate, verify_restored):
        changed = []
        old_signalled = False
        old_stopped = False
        candidate_started = False
        try:
            verify_old()
            for target, old, original, candidate, meta in self.rows:
                if target.read_bytes() != original or old.read_bytes() != original:
                    raise RuntimeError("PORTAL_PREIMAGE_CHANGED")
                write_atomic(target, candidate, *meta)
                changed.append((target, old, original, candidate, meta))
            old_signalled = True
            signal_old()
            if not wait_old():
                raise RuntimeError('PORTAL_OLD_EXIT_UNCONFIRMED')
            old_stopped = True
            candidate_started = True
            start()
            verify_candidate()
        except BaseException as error:
            try:
                if candidate_started:
                    stop_candidate()
                for target, old, original, candidate, meta in reversed(changed):
                    if target.read_bytes() != candidate or old.read_bytes() != original:
                        raise RuntimeError("PORTAL_ROLLBACK_PREIMAGE_CHANGED")
                    write_atomic(target, original, *meta)
                if old_signalled and not old_stopped:
                    old_stopped = wait_old()
                    if not old_stopped:
                        raise RuntimeError('PORTAL_OLD_EXIT_UNCONFIRMED')
                if old_stopped:
                    start()
                verify_restored()
            except BaseException as rollback_error:
                raise RuntimeError("PORTAL_ROLLBACK_NOT_VERIFIED") from rollback_error
            raise RuntimeError("PORTAL_RELEASE_REVERTED") from error
