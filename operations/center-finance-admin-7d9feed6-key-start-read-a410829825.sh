#!/bin/bash
# Status is 1 + the bitset below. The existing Actions wrapper returns only that status.
# 1 effective unit uses boot.py; 2 running process uses boot.py; 4 known boot digest;
# 8 explicit trusted-source call; 16 old archive verified; 32 new archive verified;
# 64 loader selects new archive (zero means old, after verification).
set -eu
/usr/bin/python3 -IB - <<'PY'
import ast
import hashlib
import json
import os
import re
import stat
import subprocess
from pathlib import Path

root = Path('/usr/local/lib/xuanjun-customer-center')
unit = 'xuanjun-customer-center.service'
boot = root / 'boot.py'
boot_version = '2525d23b52531b60d76b6926fde00738ed80570af070d8c0f89421dbb4f4bb71'
ops_version = '616e7360fc339b2f93bdc12a7035f4e6043a68377b58ecf2f3657bb1f336899e'
archives = ('bb4bc1119142b4af06c26985a3ff126c6dbcb716c81a837b55e3bbbba6700a78',
            'f5e5c38a278b3fea80fb9d8f8c8b41d92b604586f3d3622986380e8e20cb4cc3')
loaders = ('7d8702933463075ba322b39df43a8a46151b0ebc0404dc5f3b3eb5f234df2e85',
           'efd4396a8659aaa47ca537f73f28bb9624a34cad8b7714a3a499bc6c5b760607')
intakes = (Path('/srv/xj-shanghai-publish/registered-incoming'),
           Path('/var/lib/xj-cloud-release-intake/verified'))


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def property_value(name):
    return subprocess.check_output(['/usr/bin/systemctl','show',unit,'--property='+name,'--value'],
                                   stderr=subprocess.DEVNULL,timeout=5).decode().strip()


def safe_bytes(path):
    if path.resolve(strict=True) != path:
        raise ValueError('Bad source path')
    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022:
            raise ValueError('Unsafe source')
        if not 0 < info.st_size <= 1024*1024:
            raise ValueError('Source outside approved limit')
        raw = stream.read(info.st_size+1)
        if len(raw) != info.st_size:
            raise ValueError('Source changed')
        return raw


def direct_boot(args):
    return bool(args and Path(args[0]).name in ('python','python3') and args[1:] in (
        ['-I','-B',str(boot),'serve'], ['-IB',str(boot),'serve']))


def archived(pin):
    return any(checked_archive(directory / (prefix+pin+'.zip'),pin)
               for directory in intakes for prefix in ('ops-',''))


def checked_archive(path,pin):
    try:
        return digest(safe_bytes(path)) == pin
    except (OSError,ValueError):
        return False


def readback():
    before = (property_value('MainPID'),property_value('InvocationID'),property_value('ActiveState'))
    pid, invocation, active = before
    if not pid.isdecimal() or int(pid)<2 or not invocation or active!='active':
        return 201
    configured = property_value('ExecStart')
    proc_args = (Path('/proc') / pid / 'cmdline').read_bytes().rstrip(b'\0').split(b'\0')
    unit_boot = re.search(r'(?:^|[\s=\"\'])'+re.escape(str(boot))+r'(?=$|[\s;\"\'])',configured)
    mask = int(unit_boot is not None) | (2 if direct_boot([os.fsdecode(a) for a in proc_args]) else 0)
    manifest = {row['path']:row for row in json.loads(safe_bytes(root/'CUSTOMER_MANIFEST.json'))['files']}
    startup_raw = safe_bytes(boot)
    if digest(startup_raw)==boot_version:
        mask |= 4
    startup_tree = ast.parse(startup_raw)
    if any(isinstance(node,ast.Call)
           and (getattr(node.func,'id',None)=='main' or getattr(node.func,'attr',None)=='main')
           and any(k.arg=='management_key_source' for k in node.keywords)
           for node in ast.walk(startup_tree)):
        mask |= 8
    paths = ('scripts/pr122_customer_ops.py','scripts/shanghai_key_loader.py')
    actual = []
    for name in paths:
        raw = safe_bytes(root/name)
        row = manifest[name]
        if row['sha256']!=digest(raw) or row['size']!=len(raw):
            return 202
        actual.append(digest(raw))
    if actual[0]!=ops_version or actual[1] not in loaders:
        return 203
    if archived(archives[0]):
        mask |= 16
    if archived(archives[1]):
        mask |= 32
    if actual[1]==loaders[1]:
        mask |= 64
    after = (property_value('MainPID'),property_value('InvocationID'),property_value('ActiveState'))
    return 1+mask if before==after else 204


try:
    result = readback()
except (OSError, KeyError, ValueError, SyntaxError, subprocess.SubprocessError):
    result = 205
raise SystemExit(result)
PY
