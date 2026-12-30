#!/usr/bin/bash
set -euo pipefail
umask 077
test "$(id -u)" = 0
/usr/bin/python3.11 -IB - <<'PY'
"""One local client certificate per existing service CSR. No CLI or remote I/O."""
import ctypes
import fcntl
from hashlib import sha256
import os
from pathlib import Path
import secrets
import stat
import subprocess
from tempfile import TemporaryDirectory


def _require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def _directory(path):
    s = path.lstat()
    _require(path.is_absolute() and path.resolve(strict=True) == path and stat.S_ISDIR(s.st_mode)
             and s.st_uid == os.geteuid() and stat.S_IMODE(s.st_mode) == 0o700, 'PRIVATE_PKI_DIRECTORY_REQUIRED')
    return s.st_dev, s.st_ino


def _file(path, private=False):
    s = path.lstat()
    _require(stat.S_ISREG(s.st_mode) and s.st_uid == os.geteuid() and s.st_nlink == 1 and 0 < s.st_size <= 65536
             and not s.st_mode & (0o077 if private else 0o022), 'UNTRUSTED_PKI_INPUT')
    return s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns


def _openssl(*args, verify_request=False):
    proc = subprocess.run(['/usr/bin/openssl', *map(str, args)], stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30,
                          env={'PATH': '/usr/bin:/bin', 'LC_ALL': 'C'})
    _require(proc.returncode == 0, 'LOCAL_PKI_VALIDATION_FAILED')
    if verify_request:
        _require(any(line.strip() in (b'verify OK', b'Certificate request self-signature verify OK')
                     for line in (proc.stdout+proc.stderr).splitlines()), 'INVALID_CSR_SIGNATURE')
    return proc.stdout


def _serial():
    return hex((1 << 158) | secrets.randbits(158))


def _sync(path):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def _publish(source, destination):
    rename = ctypes.CDLL(None, use_errno=True).renameat2
    if rename(-100, os.fsencode(source), -100, os.fsencode(destination), 1):
        raise OSError(ctypes.get_errno(), 'EXCLUSIVE_PKI_PUBLICATION_FAILED')
    _sync(destination.parent)


def _public_key(key):
    _openssl('pkey', '-in', key, '-noout', '-check')
    return _openssl('pkey', '-in', key, '-pubout')


def _certificate(path, cn, public, *, ca):
    _file(path)
    args = ('x509', '-in', path, '-noout')
    _require(_openssl(*args, '-subject', '-nameopt', 'RFC2253').strip() == ('subject=CN=' + cn).encode()
             and _openssl(*args, '-pubkey') == public, 'CERTIFICATE_IDENTITY_MISMATCH')
    basic = b'CA:TRUE, pathlen:0' if ca else b'CA:FALSE'
    _require(_openssl(*args, '-ext', 'basicConstraints').splitlines()[-1].strip() == basic
             and _openssl(*args, '-ext', 'extendedKeyUsage').splitlines()[-1].strip()
             == b'TLS Web Client Authentication', 'CERTIFICATE_PURPOSE_MISMATCH')
    return sha256(_openssl('x509', '-in', path, '-outform', 'DER')).hexdigest()


def _new_ca(folder, cn):
    folder.mkdir(mode=0o700)
    key, cert = folder / 'ca.key', folder / 'ca.crt'
    config = folder.parent / 'req.cnf'
    config.write_text('[req]\ndistinguished_name=dn\n[dn]\n', encoding='ascii')
    _openssl('genpkey', '-algorithm', 'EC', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-out', key)
    key.chmod(0o600)
    _openssl('req', '-config', config, '-new', '-x509', '-sha256', '-key', key, '-subj', '/CN=' + cn,
             '-days', '3650', '-set_serial', _serial(),
             '-addext', 'basicConstraints=critical,CA:TRUE,pathlen:0',
             '-addext', 'keyUsage=critical,keyCertSign,cRLSign',
             '-addext', 'extendedKeyUsage=clientAuth',
             '-addext', 'subjectKeyIdentifier=hash', '-out', cert)
    cert.chmod(0o600)
    for path in (key, cert, folder):
        _sync(path)


def _authority(folder, cn, client_public):
    _directory(folder)
    key, cert = folder / 'ca.key', folder / 'ca.crt'
    _file(key, private=True)
    public = _public_key(key)
    _require(public != client_public, 'CA_KEY_MUST_BE_INDEPENDENT')
    digest = _certificate(cert, cn, public, ca=True)
    _openssl('verify', '-trusted', cert, '-check_ss_sig', '-x509_strict', cert)
    return digest


def _issue(root, role):
    client = root / (role + '-client-v1')
    authority = root / (role + '-client-ca-v1')
    cn = 'xj-model-intake-' + role + '-client'
    key, csr, leaf = (client / name for name in ('client.key', 'client.csr', 'client.crt'))

    def inputs():
        return _directory(root), _directory(client), _file(key, private=True), _file(csr)

    original = inputs()
    public = _public_key(key)
    _openssl('req', '-in', csr, '-noout', '-verify', verify_request=True)
    _require(_openssl('req', '-in', csr, '-noout', '-subject', '-nameopt', 'RFC2253').strip()
             == ('subject=CN=' + cn).encode() and _openssl('req', '-in', csr, '-noout', '-pubkey') == public,
             'CSR_IDENTITY_MISMATCH')
    _require(inputs() == original, 'CSR_CHANGED')
    issued = os.path.lexists(leaf)
    ca_cert = authority / 'ca.crt'
    if not os.path.lexists(authority):
        _require(not issued, 'EXISTING_LEAF_WITHOUT_AUTHORITY')
        with TemporaryDirectory(prefix='.issue-', dir=root) as temp:
            staged = Path(temp) / 'authority'
            _new_ca(staged, cn + '-ca')
            _authority(staged, cn + '-ca', public)
            _require(inputs() == original and not os.path.lexists(leaf), 'CSR_OR_LEAF_CHANGED')
            _publish(staged, authority)
    ca_sha = _authority(authority, cn + '-ca', public)
    original_ca = (_directory(authority), _file(authority / 'ca.key', True), _file(ca_cert))

    def verify(path):
        identity = _file(path)
        pin = _certificate(path, cn, public, ca=False)
        _openssl('verify', '-purpose', 'sslclient', '-x509_strict', '-trusted', ca_cert, path)
        _require(identity == _file(path) and inputs() == original and
                 original_ca == (_directory(authority), _file(authority / 'ca.key', True), _file(ca_cert)),
                 'PKI_SOURCE_CHANGED')
        return pin

    if not issued:
        with TemporaryDirectory(prefix='.issue-', dir=client) as temp:
            staged = Path(temp) / 'client.crt'
            extensions = Path(temp) / 'client.cnf'
            extensions.write_text('[client]\nbasicConstraints=critical,CA:FALSE\n'
                                  'keyUsage=critical,digitalSignature\nextendedKeyUsage=clientAuth\n'
                                  'subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid:always\n',
                                  encoding='ascii')
            _openssl('x509', '-req', '-in', csr, '-sha256', '-days', '365',
                     '-CA', ca_cert, '-CAkey', authority / 'ca.key', '-set_serial', _serial(),
                     '-extfile', extensions, '-extensions', 'client', '-out', staged)
            staged.chmod(0o600)
            verify(staged)
            _sync(staged)
            _publish(staged, leaf)
    pin = verify(leaf)
    return dict(role=role, created=not issued, peer_pin=pin, ca_sha256=ca_sha)


def issue(root, role):
    """Production root or an unprivileged disposable fixture."""
    root = Path(root)
    _require((root == Path('/var/lib/xj-model-intake-pki')) == (os.geteuid() == 0)
             and role in ('sh-status', 'uk-scope'), 'LOCAL_CLIENT_ROLE_REQUIRED')
    identity = _directory(root)
    fd = os.open(root, os.O_DIRECTORY | os.O_NOFOLLOW | os.O_RDONLY | os.O_CLOEXEC)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        _require(identity == _directory(root) and os.path.samestat(os.fstat(fd), root.lstat()), 'PKI_ROOT_CHANGED')
        return _issue(root, role)
    finally:
        os.close(fd)

from pathlib import Path
issue(Path('/var/lib/xj-model-intake-pki'),'sh-status')
PY
