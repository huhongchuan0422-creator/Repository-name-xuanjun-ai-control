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


import signal
import stat
import sys
import time

phase = 60
def failed(kind, error, trace):
    print('ORBIT_TRANSFER_FAILED_PHASE', phase, kind.__name__, file=sys.stderr)
    raise SystemExit(phase)

sys.excepthook = failed


def swap_config(expected, new):
    info = conf.lstat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or conf.read_bytes() != expected:
        raise ValueError('configuration drift')
    fd, temporary = tempfile.mkstemp(prefix='.orbit-transfer-', dir=conf.parent)
    try:
        with os.fdopen(fd, 'wb') as handle:
            os.fchmod(handle.fileno(), stat.S_IMODE(info.st_mode))
            os.fchown(handle.fileno(), info.st_uid, info.st_gid)
            handle.write(new)
            handle.flush()
            os.fsync(handle.fileno())
        if conf.read_bytes() != expected:
            raise ValueError('configuration drift')
        os.replace(temporary, conf)
        directory = os.open(conf.parent, os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def reload_nginx():
    subprocess.run(['/usr/sbin/nginx','-t'], check=True)
    pid = int(Path('/run/nginx.pid').read_text())
    process = Path('/proc') / str(pid)
    if (pid <= 1 or (process/'exe').resolve() != Path('/usr/sbin/nginx').resolve()
            or not (process/'cmdline').read_bytes().startswith(b'nginx: master')):
        raise ValueError('nginx master changed')
    os.kill(pid, signal.SIGHUP)
    time.sleep(1)


def verify_before(digests):
    for name, expected in digests.items():
        if sha256(read_asset(name)) != expected:
            raise ValueError('before asset drift: ' + name)


def verify_after(payload):
    global phase
    for url, name in ROUTES:
        phase = 65
        if read_asset(name) != payload[name]:
            raise ValueError('candidate asset mismatch: ' + name)
        reply = subprocess.check_output([
            '/usr/bin/curl', '--noproxy', '*', '--resolve', 'xuanjunai.xin:443:127.0.0.1',
            '-fsS', '--max-time', '10', '-D', '-', '-H', 'Accept-Encoding: gzip',
            'https://xuanjunai.xin' + url,
        ])
        head, separator, body = reply.partition(b'\r\n\r\n')
        phase = 66
        if not separator or b'content-encoding: gzip' not in head.lower().split(b'\r\n'):
            raise ValueError('gzip header mismatch: ' + name)
        phase = 67
        if body != payload[name+'.gz']:
            raise ValueError('gzip body mismatch: ' + name)


with open('/var/lib/xuanjun-pr122-site-hub/transaction.lock', 'rb') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    if not all(path.resolve() == path for path in (conf, archive, area, receipt)):
        raise ValueError('release path changed')
    phase = 61
    digests, payload = read_bundle(archive)
    before, after = ((receipt/name).read_bytes() for name in ('before','after'))
    if sha256(after) != (receipt/'ok').read_text() or after != prepare_routes(before.decode(),str(area)).encode():
        raise ValueError('invalid preflight configuration')
    phase = 62
    for name, body in payload.items():
        path = area/'global-orbit'/name
        if path.resolve() != path or path.read_bytes() != body:
            raise ValueError('candidate file changed: ' + name)
    if conf.read_bytes() == after:
        verify_after(payload)
        print('ORBIT_TRANSFER_ALREADY_ACTIVE',PIN)
    else:
        if conf.read_bytes() != before:
            raise ValueError('configuration drift')
        phase = 60
        verify_before(digests)
        try:
            phase = 63
            swap_config(before, after)
            phase = 64
            reload_nginx()
            verify_after(payload)
        except BaseException:
            original_phase = phase
            phase = 68
            if conf.read_bytes() == after:
                swap_config(after, before)
                reload_nginx()
            verify_before(digests)
            print('ORBIT_TRANSFER_ROLLED_BACK', PIN)
            phase = original_phase
            raise
        print('ORBIT_TRANSFER_ACTIVATED_AND_VERIFIED', PIN)
PY
