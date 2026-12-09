"""Restore the two pinned F client trees on the original Shanghai runner."""

import hashlib
import json
import re
import stat
import subprocess
import sys
from pathlib import Path
from zipfile import ZipFile


ORIGINAL = '738aa53ec26452eda3c38c1ce9b124fb55a9b1ea9f8ff3a5e3e4d2256b1d3b70'
BASE = 'df725400e6c8acac4eb735f4a615a7fb1951d8b6c87aa7bc7ceffff30a47d8ba'
R4 = 'c5a4f648b38d6c6e12fbafbf9b955bdc9370d0c4d7b4ab4a84e29d73d354b25d'
OVERLAY = {
    'pages/checkout/index.js': 'd7d6ff42d5e062866962914dbe4f750a1ef0ca6caed01a304dc34327d65d082f',
    'pages/checkout/index.wxml': 'eb4735e70bba0bd9ffe088114496932823c9d047f5c015c9b66de77490093b22',
    'payment.js': 'a2fad8928e9c108ceac58e46033623f6ff199faf80aa1cc0edcf47b2631daea9',
    'session.js': '991b4ffcb63c2762b6ce0882505b6e316b235759812e5492a70c37610dbb606a',
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def tree(root):
    files = {item.relative_to(root).as_posix(): digest(item.read_bytes())
             for item in root.rglob('*') if item.is_file() and not item.is_symlink()}
    if len(files) != 60:
        raise ValueError('F_R4_WRONG_SOURCE_COUNT')
    return digest(json.dumps(files, sort_keys=True, separators=(',', ':')).encode())


def main():
    archive, project, tools, overlay = map(Path, sys.argv[1:])
    file_info = archive.lstat()
    if (not stat.S_ISREG(file_info.st_mode) or stat.S_IMODE(file_info.st_mode) != 0o600
            or digest(archive.read_bytes()) != ORIGINAL):
        raise ValueError('F_R4_ORIGINAL_ARCHIVE_MISMATCH')
    project.mkdir(mode=0o700)
    with ZipFile(archive) as source:
        manifests = [name for name in source.namelist() if name.rsplit('/', 1)[-1] == 'F-PREPARED-MANIFEST.json']
        if len(manifests) != 1:
            raise ValueError('F_R4_ORIGINAL_MANIFEST_COUNT')
        manifest = manifests[0]
        prefix = manifest.removesuffix('F-PREPARED-MANIFEST.json') + 'source/'
        for name, expected in json.loads(source.read(manifest))['files'].items():
            if not re.fullmatch(r'[\w./-]+', name, re.ASCII) or name.startswith('/') or '..' in name.split('/'):
                raise ValueError('F_R4_UNSAFE_SOURCE_PATH')
            info = source.getinfo(prefix + name)
            content = source.read(info)
            if stat.S_ISLNK(info.external_attr >> 16) or digest(content) != expected:
                raise ValueError('F_R4_ORIGINAL_FILE_MISMATCH')
            destination = project / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.write_bytes(content)
    subprocess.run([sys.executable, '-I', '-B', str(tools / 'f0138-amend.py'),
                    str(archive), str(project), str(tools / 'profile.index.js')], check=True)
    if tree(project) != BASE:
        raise ValueError('F_R4_WRONG_F0138_TREE')
    for name, expected in OVERLAY.items():
        content = (overlay / name).read_bytes()
        if digest(content) != expected:
            raise ValueError('F_R4_OVERLAY_MISMATCH')
        (project / name).write_bytes(content)
    if tree(project) != R4:
        raise ValueError('F_R4_TARGET_TREE_MISMATCH')
    print('F_R4_TARGET_TREE_VERIFIED')


if __name__ == '__main__':
    main()
