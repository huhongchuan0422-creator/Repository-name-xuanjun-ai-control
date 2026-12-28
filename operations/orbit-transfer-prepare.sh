#!/bin/sh
set -eu
python3 -I - <<'PY'
"""Prepare immutable Orbit assets and configuration preimages without activation."""

import gzip
import hashlib
import io
import json
import os
from pathlib import Path
import tempfile
import zipfile


PIN = "9bfc79d2a7138220eeaa1e7300282c925fae7fd70935f79050084868a420995f"
ASSETS = ("index.html", "boundaries.js", "earth-daymap-data.js", "orbit-e799.js")


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def read_bundle(path):
    with path.open("rb") as source:
        data = source.read(4_812_690)
    if len(data) != 4_812_689 or sha256(data) != PIN:
        raise ValueError("candidate archive mismatch")
    assets = tuple(name + suffix for name in ASSETS for suffix in ("", ".gz"))
    with zipfile.ZipFile(io.BytesIO(data)) as bundle:
        expected = {"manifest.json", *("after/" + name for name in assets)}
        if len(bundle.namelist()) != len(expected) or set(bundle.namelist()) != expected:
            raise ValueError("candidate archive entries mismatch")
        manifest = json.loads(bundle.read("manifest.json"))
        payload = {name: bundle.read("after/" + name) for name in assets}
    if {"after/" + name: sha256(body) for name, body in payload.items()} != manifest["after"]:
        raise ValueError("candidate entry digest mismatch")
    for name in ASSETS:
        if gzip.decompress(payload[name + ".gz"]) != payload[name]:
            raise ValueError(f"gzip entry disagrees with {name}")
    return manifest["before"], payload


def retain(path, body, mode):
    if path.resolve() != path:
        raise ValueError(f"unexpected path: {path.name}")
    if not path.exists():
        with tempfile.NamedTemporaryFile(dir=path.parent, prefix=".orbit-prepare-") as temp:
            os.fchmod(temp.fileno(), mode)
            temp.write(body)
            temp.flush()
            os.fsync(temp.fileno())
            try:
                os.link(temp.name, path)
            except FileExistsError:
                pass
        fd = os.open(path.parent, os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    if (path.is_symlink() or not path.is_file()
            or path.stat().st_uid != os.geteuid()
            or path.stat().st_mode & 0o022 or path.read_bytes() != body):
        raise ValueError(f"prepared file drift: {path.name}")


def prepare(archive, area, receipt, conf, read_asset, build_routes, check_syntax):
    """Run under the original website release lock."""
    before_digests, payload = read_bundle(archive)
    before = conf.read_bytes()
    for name in ASSETS:
        if sha256(read_asset(name)) != before_digests[name]:
            raise ValueError(f"live asset drift: {name}")
    after = build_routes(before.decode(), str(area)).encode()
    check_syntax(after)
    for directory, mode in ((area, 0o755), (area / "global-orbit", 0o755), (receipt, 0o700)):
        if directory.resolve() != directory:
            raise ValueError("unexpected prepare directory")
        directory.mkdir(mode=mode, exist_ok=True)
        if directory.stat().st_uid != os.geteuid() or directory.stat().st_mode & 0o022:
            raise ValueError("unexpected prepare directory permissions")
    for name, body in payload.items():
        retain(area / "global-orbit" / name, body, 0o644)
    retain(receipt / "before", before, 0o600)
    retain(receipt / "after", after, 0o600)
    if conf.read_bytes() != before:
        raise ValueError("live configuration changed during preparation")
    retain(receipt / "ok", sha256(after).encode(), 0o600)



from pathlib import PurePosixPath
import re


ROUTES = (
    ("/global-orbit/", "index.html"),
    ("/global-orbit/boundaries.js", "boundaries.js"),
    ("/global-orbit/earth-daymap-data.js", "earth-daymap-data.js"),
    ("/global-orbit/orbit-e799.js", "orbit-e799.js"),
)


def prepare_routes(config: str, release_root: str) -> str:
    """Return the candidate config. The caller retains the original for rollback."""
    root = PurePosixPath(release_root)
    if not root.is_absolute() or ".." in root.parts or not re.fullmatch(
        r"/[a-zA-Z0-9_./-]+", release_root
    ):
        raise ValueError("invalid release root")

    for url, filename in ROUTES:
        location = re.compile(
            r"(location\s+=\s+" + re.escape(url)
            + r"\s*\{)((?:[^{}]|\{[^{}]*\})*)\}"
        )
        matches = list(location.finditer(config))
        if len(matches) != 1:
            raise ValueError(f"expected exactly one location for {url}")
        match = matches[0]
        body = match[2]
        expected = f"try_files /global-orbit/{filename} =404;"
        if body.count(expected) != 1:
            raise ValueError(f"unknown static-file rule for {url}")
        roots = list(re.finditer(r"(?<![\w-])root\s+[^;{}]+;", body))
        if len(roots) > 1 or re.search(r"\balias\s+|\bgzip_static\s+", body):
            raise ValueError(f"ambiguous static-file rule for {url}")
        if roots:
            existing = roots[0]
            body = body[:existing.start()] + body[existing.end():]
        config = (
            config[:match.start(2)]
            + f" root {root}; gzip_static on;"
            + body
            + config[match.end(2):]
        )
    return config

import fcntl
import subprocess

conf = Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
release = 'pr122-orbit-transfer-' + PIN[:16]
area = Path('/var/www/wenwenwenyiyiyi.work/public-deltas') / release
receipt = Path('/var/lib/xj-cloud-release-intake') / release
archive = Path('/srv/xj-shanghai-publish/registered-incoming') / ('ops-' + PIN + '.zip')


def read_asset(name):
    route = next(url for url, file in ROUTES if file == name)
    return subprocess.check_output([
        '/usr/bin/curl', '--noproxy', '*', '--resolve', 'xuanjunai.xin:443:127.0.0.1',
        '-fsS', '--max-time', '15', 'https://xuanjunai.xin' + route,
    ])


def check_syntax(after):
    main = Path('/etc/nginx/nginx.conf').read_text()
    include = re.compile(r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$')
    if len(include.findall(main)) != 1:
        raise ValueError('unrecognized nginx include')
    with tempfile.TemporaryDirectory(prefix='orbit-transfer-prepare-') as name:
        temporary = Path(name)
        candidate = temporary / 'site.conf'
        candidate.write_bytes(after)
        paths = sorted(conf.parent.glob('*.conf'))
        inc = '\n'.join('include ' + str(candidate if p == conf else p) + ';' for p in paths)
        config = temporary / 'nginx.conf'
        config.write_text(include.sub(lambda _: inc, main))
        subprocess.run(['/usr/sbin/nginx', '-t', '-c', str(config)], check=True)


with open('/var/lib/xuanjun-pr122-site-hub/transaction.lock', 'rb') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    if conf.resolve() != conf or archive.resolve() != archive:
        raise ValueError('unexpected production or archive path')
    prepare(archive, area, receipt, conf, read_asset, prepare_routes, check_syntax)
    print('ORBIT_TRANSFER_PREPARED', PIN)
PY
