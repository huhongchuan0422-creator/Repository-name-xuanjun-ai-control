#!/bin/bash
set -eu
umask 077
/usr/bin/python3 -IB - <<'PY'
import subprocess as sp,re
unit='xj-preview-9d08541e'
log=sp.run(['journalctl','-u',unit+'.service','-n','60','--no-pager','-o','cat'],capture_output=True).stdout
for i,word in enumerate([b'CHECK failed database',b'CHECK failed web',b'CHECK failed isolated imports',b'CHECK failed input',b'CHECK failed app',b'CHECK failed listener',b'PermissionError',b'FileNotFoundError',b'ImportError',b'Failed at step',b'ModuleNotFound',b'No module named',b'Operation not permitted',b'CHECK failed management',b"can't open file",b'SyntaxError',b'CHECK ready',b'not a zip',b'Traceback',b'Failed to execute']):
 if word in log:raise SystemExit(160+i)
raise SystemExit(180 if log else 181)
PY
