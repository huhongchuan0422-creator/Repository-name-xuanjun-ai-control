#!/bin/sh
set -eu
python3 -I - <<'PY'
import gzip
import http.client
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time

with tempfile.TemporaryDirectory(prefix="orbit-transfer-http-") as name:
    root = Path(name)
    root.chmod(0o755)
    routes = (("","index.html"), ("boundaries.js","boundaries.js"),
              ("earth-daymap-data.js","earth-daymap-data.js"), ("orbit-e799.js","orbit-e799.js"))
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    for revision in ("before", "after"):
        directory = root/revision/"global-orbit"
        directory.mkdir(parents=True)
        for _, item in routes:
            body = (revision + ":" + item).encode()
            (directory/item).write_bytes(body)
            if revision == "after":
                (directory/(item+".gz")).write_bytes(gzip.compress(body))
    for revision in ("before", "after", "before"):
        config = root/"nginx.conf"
        locations = " ".join(
            f"location = /global-orbit/{route} {{ root {root/revision}; "
            f"gzip_static {'on' if revision == 'after' else 'off'}; "
            f"try_files /global-orbit/{item} =404; }}" for route, item in routes
        )
        config.write_text(f"pid {root}/nginx.pid; error_log {root}/error.log; "
                          f"events {{}} http {{ access_log off; server {{ "
                          f"listen 127.0.0.1:{port}; {locations} }} }}")
        process = subprocess.Popen(["/usr/sbin/nginx", "-p", name, "-c", str(config),
                                    "-g", "daemon off;"], stdout=subprocess.DEVNULL)
        try:
            for attempt in range(50):
                if process.poll() is not None:
                    raise SystemExit(41)
                try:
                    with socket.create_connection(("127.0.0.1", port), .2):
                        break
                except OSError:
                    time.sleep(.05)
            else:
                raise SystemExit(42)
            for route, item in routes:
                for accept in ("gzip", "identity"):
                    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=2)
                    connection.request("GET", "/global-orbit/"+route, headers={"Accept-Encoding": accept})
                    response = connection.getresponse()
                    body = response.read()
                    compressed = revision == "after" and accept == "gzip"
                    assert response.status == 200
                    assert (response.getheader("Content-Encoding") == "gzip") == compressed
                    assert (gzip.decompress(body) if compressed else body) == (revision+":"+item).encode()
                    connection.close()
        finally:
            process.terminate()
            process.wait(timeout=8)
    print("ORBIT_TRANSFER_HTTP_PREFLIGHT_24_OK")
PY
