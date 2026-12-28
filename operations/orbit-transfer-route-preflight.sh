#!/bin/sh
set -eu
python3 -I - <<'PY'
"""Prepare the four exact Nginx locations for the Orbit transfer release."""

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

import pathlib
import subprocess
import tempfile

conf = pathlib.Path('/etc/nginx/conf.d/pr122-xuanjunai-https.conf')
with tempfile.TemporaryDirectory(prefix='orbit-transfer-check-') as directory:
    workspace = pathlib.Path(directory)
    candidate = workspace/'site.conf'
    candidate.write_text(prepare_routes(conf.read_text(), '/var/www/wenwenwenyiyiyi.work/public-deltas/pr122-orbit-transfer-9bfc79d2a7138220'))
    main = pathlib.Path('/etc/nginx/nginx.conf').read_text()
    include = re.compile(r'(?m)^([ \t]*)include\s+/etc/nginx/conf\.d/\*\.conf;[ \t]*$')
    assert len(include.findall(main)) == 1
    inc = '\n'.join('include '+str(candidate if x == conf else x)+';' for x in sorted(conf.parent.glob('*.conf')))
    main_path = workspace/'nginx.conf'
    main_path.write_text(include.sub(lambda _: inc, main))
    subprocess.run(['/usr/sbin/nginx', '-t', '-c', str(main_path)], check=True)
    print('ORBIT_TRANSFER_NGINX_SYNTAX_OK')
PY
