"""Capture a verified portal startup for candidate execution and rollback."""
import fcntl
import os
import re
import resource
import select
import signal
import stat
import subprocess
import sys
import time
from pathlib import Path

NAMED = {
    b'--applicant-aliyun-ocr-relay-caller-fd': 0o400,
    b'--applicant-aliyun-direct-sign-fd': 0o600,
}
OCR_FLAG = re.compile(rb'--(?:applicant-)?ocr-[a-z-]+')
REFERENCE = re.compile(rb'(?:/proc/self/fd/|fd:/*)?([0-9]{1,4})')
EXEC = """
import os, sys
count=int(sys.argv[1])
mapping=[tuple(map(int, item.split(':'))) for item in sys.argv[2:2+count]]
groups, gid, uid, *command=sys.argv[2+count:]
for original, destination in mapping:
    os.dup2(original,destination,inheritable=True)
for original, _ in mapping:
    os.close(original)
os.umask(0o077)
os.setgroups([int(group) for group in groups.split(',') if group])
os.setgid(int(gid))
os.setuid(int(uid))
os.execve(command[0],command,os.environ)
"""


class Startup:
    def __init__(self, root, socket, owner, original_preflight, *, recover_previous_cutover=False):
        self.root = root
        self.socket = socket
        self.owner = owner
        self.preflight = original_preflight
        self.recover_previous_cutover = recover_previous_cutover
        self.old = owner(socket)
        self.pidfd = os.pidfd_open(self.old)
        self.descriptors = {}
        self.child = None
        try:
            self.capture(original_preflight)
        except BaseException:
            self.close()
            raise

    def capture(self, preflight):
        proc = Path('/proc') / str(self.old)
        if (proc / 'cwd').resolve() != self.root:
            raise RuntimeError('PORTAL_PROCESS_ROOT_CHANGED')
        status = (proc / 'status').read_text()
        self.verify_capture_identity(preflight, proc, status)
        process = proc.stat()
        self.uid, self.gid = process.st_uid, process.st_gid
        self.groups = ','.join(re.search(r'(?m)^Groups:[ \t]*(.*)$', status)[1].split())
        self.argv = (proc / 'cmdline').read_bytes().removesuffix(b'\0').split(b'\0')
        if self.uid <= 0 or Path(os.fsdecode(self.argv[0])).resolve() != (proc/'exe').resolve():
            raise RuntimeError('PORTAL_INTERPRETER_CHANGED')
        if not any(part == b'scripts.community_platform_host'
                   or part.endswith(b'/scripts/community_platform_host.py') for part in self.argv):
            raise RuntimeError('PORTAL_ENTRY_CHANGED')
        encoded = (proc/'environ').read_bytes()
        profile = {b'HOME', b'COMMUNITY_F_REPORT_SOCKET'}
        additions = {}
        original = []
        for item in encoded.split(b'\0'):
            if not item:
                continue
            key, separator, value = item.partition(b'=')
            if key not in profile:
                original.append(item)
                continue
            if not separator or key in additions:
                raise RuntimeError('DUPLICATE_PORTAL_PROFILE_INPUT')
            additions[key] = value
        if additions.keys() != profile:
            raise RuntimeError('PORTAL_PROFILE_INPUTS_CHANGED')
        home = Path(os.fsdecode(additions[b'HOME']))
        report = Path(os.fsdecode(additions[b'COMMUNITY_F_REPORT_SOCKET']))
        if not home.is_absolute() or home.resolve() != home:
            raise RuntimeError('PORTAL_HOME_UNTRUSTED')
        if (not report.is_absolute() or Path('/run') not in report.parents
                or report.resolve() != report or report.exists() and not report.is_socket()):
            raise RuntimeError('PORTAL_REPORT_SOCKET_UNTRUSTED')
        self.environment = {}
        for item in original:
            key, separator, value = item.partition(b'=')
            if not separator or key in self.environment:
                raise RuntimeError('INVALID_PROCESS_ENVIRONMENT')
            self.environment[key] = value
        retired = {b'COMMUNITY_SOURCE_SHA', b'LD_LIBRARY_PATH', b'PYTHONUNBUFFERED'}
        expected = {os.fsencode(key) for key in preflight.ENVS} - retired
        if self.environment.keys() != expected:
            raise RuntimeError('PORTAL_ENVIRONMENT_CONTRACT_CHANGED')
        self.environment.update(additions)
        requested = {}
        names = set()
        for index, argument in enumerate(self.argv):
            flag, separator, value = argument.partition(b'=')
            if flag not in NAMED and not OCR_FLAG.fullmatch(flag):
                continue
            value = value if separator else self.argv[index+1]
            match = REFERENCE.fullmatch(value)
            if match is None or int(match[1]) < 3:
                if flag in NAMED:
                    raise RuntimeError('PROTECTED_ARGUMENT_REQUIRED')
                continue
            number = int(match[1])
            if flag in NAMED:
                if flag in names or requested.get(number) is not None:
                    raise RuntimeError('PROTECTED_ARGUMENT_REPEATED')
                requested[number] = flag
                names.add(flag)
            else:
                requested.setdefault(number, None)
        if names != NAMED.keys():
            raise RuntimeError('NAMED_STARTUP_INPUTS_CHANGED')
        for key, value in self.environment.items():
            key, value = os.fsencode(key), os.fsencode(value)
            if b'OCR' in key and key.endswith(b'_FD') and value.isdigit() and int(value) >= 3:
                requested.setdefault(int(value), None)
        minimum = max(requested) + 1
        limit = resource.getrlimit(resource.RLIMIT_NOFILE)[0]
        if limit != resource.RLIM_INFINITY and minimum + len(requested) > limit:
            raise RuntimeError('STARTUP_DESCRIPTOR_LIMIT')
        inodes = set()
        for number, flag in requested.items():
            inode = self.capture_descriptor(proc, number, flag, minimum)
            if flag is not None:
                if inode in inodes:
                    raise RuntimeError('PROTECTED_INPUTS_SHARE_INODE')
                inodes.add(inode)
        self.verify_old()

    def verify_capture_identity(self, preflight, proc, status):
        try:
            preflight.identity_from_status(status)
        except Exception as fault:
            if not self.recover_previous_cutover or str(fault) != 'PROCESS_AUTHORITY_CHANGED':
                raise
            # Only the previous detached release may be migrated from its known
            # old file-creation mask. All other original fields still match.
            units = set(re.findall(r'(?:^|/)(xj-f-portal-cutover-[A-Za-z0-9]+\.service)(?:/|$)',
                                   (proc/'cgroup').read_text(), re.M))
            if len(units) != 1:
                raise RuntimeError('PREVIOUS_PORTAL_CUTOVER_NOT_VERIFIED') from fault
            [unit] = units
            details = dict(line.split('=', 1) for line in subprocess.check_output(
                ['/usr/bin/systemctl', 'show', unit, '-p', 'MainPID', '-p', 'Transient',
                 '-p', 'RemainAfterExit', '-p', 'SubState'], text=True, timeout=5).splitlines()
                if '=' in line)
            if details != {'MainPID':'0', 'Transient':'yes', 'RemainAfterExit':'yes', 'SubState':'exited'}:
                raise RuntimeError('PREVIOUS_PORTAL_CUTOVER_NOT_VERIFIED') from fault
            recovered, count = re.subn(r'(?m)^(Umask:[ \t]*)0022$', r'\g<1>0077', status)
            if count != 1:
                raise RuntimeError('PREVIOUS_PORTAL_MASK_NOT_VERIFIED') from fault
            preflight.identity_from_status(recovered)

    def capture_descriptor(self, proc, number, flag, minimum):
        ref = proc/'fd'/str(number)
        meta = ref.stat()
        inode = meta.st_dev, meta.st_ino
        if not stat.S_ISREG(meta.st_mode) or meta.st_nlink != 1:
            raise RuntimeError('INVALID_STARTUP_INPUT')
        if flag is None:
            if meta.st_uid != self.uid or meta.st_mode & 0o077:
                raise RuntimeError('STARTUP_INPUT_MUST_BE_PRIVATE')
        else:
            uid = 0 if flag == b'--applicant-aliyun-direct-sign-fd' else self.uid
            path = Path(os.readlink(ref))
            if (meta.st_uid != uid or stat.S_IMODE(meta.st_mode) != NAMED[flag]
                    or not path.is_absolute() or path.resolve(strict=True) != path
                    or not os.path.samefile(path,ref)):
                raise RuntimeError('NAMED_STARTUP_INPUT_IDENTITY_CHANGED')
        info = (proc/'fdinfo'/str(number)).read_text()
        flags = int(re.search(r'(?m)^flags:\s+([0-7]+)',info)[1],8)
        if flags & os.O_ACCMODE != os.O_RDONLY or flags & getattr(os,'O_PATH',0):
            raise RuntimeError('STARTUP_INPUT_NOT_READONLY')
        fd = os.open(ref,os.O_RDONLY|os.O_CLOEXEC)
        try:
            opened = os.fstat(fd)
            if (opened.st_dev,opened.st_ino) != inode:
                raise RuntimeError('STARTUP_INPUT_CHANGED_DURING_CAPTURE')
            self.descriptors[number] = fcntl.fcntl(fd,fcntl.F_DUPFD_CLOEXEC,minimum)
        finally:
            os.close(fd)
        return inode

    def verify_old(self):
        if self.wait_old(0) or self.owner(self.socket) != self.old:
            raise RuntimeError('PORTAL_LISTENER_CHANGED')

    def signal_old(self):
        self.verify_old()
        signal.pidfd_send_signal(self.pidfd,signal.SIGTERM)

    def wait_old(self, seconds=8):
        poll = select.poll()
        poll.register(self.pidfd,select.POLLIN)
        return bool(poll.poll(int(seconds*1000)))

    def start(self):
        if os.path.lexists(self.socket):
            raise RuntimeError('PORTAL_SOCKET_NOT_QUIESCENT')
        mapping = [f'{source}:{destination}' for destination, source in self.descriptors.items()]
        self.child = subprocess.Popen(
            [sys.executable,'-IB','-c',EXEC,str(len(mapping)),*mapping,
             self.groups,str(self.gid),str(self.uid),*self.argv],
            cwd=self.root,env=self.environment,pass_fds=tuple(self.descriptors.values()),
            start_new_session=True,stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,
        )

    def verify_started(self, health):
        if self.child is None:
            raise RuntimeError('PORTAL_NO_CANDIDATE_PROCESS')
        for _ in range(24):
            if self.child.poll() is not None:
                raise RuntimeError('PORTAL_PROCESS_EXITED')
            try:
                if self.owner(self.socket) == self.child.pid and health():
                    proc = Path('/proc') / str(self.child.pid)
                    self.preflight.identity_from_status((proc/'status').read_text())
                    return
            except (OSError,RuntimeError):
                pass
            time.sleep(.2)
        raise RuntimeError('PORTAL_START_NOT_VERIFIED')

    def stop_candidate(self):
        if self.child is None:
            return
        if self.child.poll() is None:
            self.child.terminate()
            self.child.wait(timeout=8)
        self.child = None

    def close(self):
        for fd in self.descriptors.values():
            os.close(fd)
        os.close(self.pidfd)

def restore_original_lock_files(lock_module):
    """Recreate a missing lock file only in its verified original directory."""
    import ast

    tree = ast.parse(Path(lock_module.__file__).read_bytes())
    writer = next(node for node in tree.body if isinstance(node, ast.FunctionDef)
                  and node.name == 'writer_locks')
    [assignment] = [node.value for node in ast.walk(writer)
                    if isinstance(node, ast.Assign) and any(
                        isinstance(target, ast.Name) and target.id == 'directory'
                        for target in node.targets)]
    if (not isinstance(assignment, ast.BinOp) or not isinstance(assignment.op, ast.Add)
            or not isinstance(assignment.left, ast.Constant)
            or not isinstance(assignment.left.value, str)
            or not isinstance(assignment.right, ast.Name) or assignment.right.id != 'path'):
        raise RuntimeError('ORIGINAL_LOCK_DIRECTORY_SCHEMA_CHANGED')

    for name in lock_module.ROOTS:
        root = Path(assignment.left.value + name)
        if not root.is_absolute() or root.resolve() != root:
            raise RuntimeError('ORIGINAL_LOCK_DIRECTORY_UNTRUSTED')
        try:
            directory = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        except FileNotFoundError:
            raise RuntimeError('ORIGINAL_LOCK_DIRECTORY_MISSING') from None
        try:
            info = os.fstat(directory)
            if info.st_uid != 0 or info.st_mode & 0o022:
                raise RuntimeError('ORIGINAL_LOCK_DIRECTORY_UNTRUSTED')
            try:
                fd = os.open('lock', os.O_RDWR | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                             0o600, dir_fd=directory)
            except FileExistsError:
                continue
            try:
                os.fchmod(fd, 0o600)
                os.fsync(fd)
            finally:
                os.close(fd)
        finally:
            os.close(directory)

def failure_code(error):
    """Report the release stage without exposing environment or input values."""
    import traceback

    codes = {
        'PORTAL_RELEASE_REVERTED': 6,
        'PORTAL_ROLLBACK_NOT_VERIFIED': 7,
        'ORIGINAL_LOCK_DIRECTORY_MISSING': 8,
    }
    if str(error) in codes:
        return codes[str(error)]
    frames = traceback.extract_tb(error.__traceback__)
    for inner in reversed(frames):
        if inner.filename == 'portal-protected-startup.py':
            return 300 + inner.lineno
        if inner.filename == 'portal-release-transaction.py':
            return 700 + inner.lineno
        if Path(inner.filename).name == 'preflight.py':
            return 500 + inner.lineno
    return 100 + frames[0].lineno
