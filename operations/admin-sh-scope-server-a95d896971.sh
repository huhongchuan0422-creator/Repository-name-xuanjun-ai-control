#!/usr/bin/bash
set -eu
umask 077
test "$(id -u)" = 0
/usr/bin/python3.11 -IB - <<'PY'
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
from ipaddress import ip_address
import re
def _name(host):
 _require(type(host) is str and host.isascii() and '%' not in host, 'SERVER_HOST_REQUIRED')
 try:
  addr = ip_address(host)
 except ValueError:
  _require(0 < len(host) <= 253 and not re.fullmatch(r'[0-9.]+', host)
    and all(re.fullmatch(r'[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?', label)
      for label in host.split('.')), 'INVALID_SERVER_DNS')
  return 'DNS', host.lower()
 _require(not addr.is_unspecified and not addr.is_multicast, 'INVALID_SERVER_IP')
 return 'IP', str(addr)
def _san(value, kind, host):
 prefix = 'IP Address:' if kind == 'IP' else 'DNS:'
 _require(value.startswith(prefix) and _name(value[len(prefix):]) == (kind, host), 'SERVER_SAN_CHANGED')
def _new(folder, cn, san=None):
 folder.mkdir(mode=0o700)
 key = folder / ('server.key' if san else 'ca.key')
 out = folder / ('server.csr' if san else 'ca.crt')
 config = folder.parent / 'request.cnf'
 config.write_text('[req]\ndistinguished_name=dn\n[dn]\n', encoding='ascii')
 _openssl('genpkey', '-algorithm', 'EC', '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-out', key)
 key.chmod(0o600)
 opts = (['-addext', 'subjectAltName=' + san] if san else
   ['-x509', '-days', '3650', '-set_serial', _serial(),
   '-addext', 'basicConstraints=critical,CA:TRUE,pathlen:0',
   '-addext', 'keyUsage=critical,keyCertSign,cRLSign',
   '-addext', 'subjectKeyIdentifier=hash'])
 _openssl('req', '-config', config, '-new', '-sha256', '-key', key, '-subj', '/CN=' + cn,
   '-addext', 'extendedKeyUsage=serverAuth', *opts, '-out', out)
 out.chmod(0o600)
 for path in (key, out, folder):
  _sync(path)
def _cert(path, cn, public, ca=False):
 _file(path)
 args = ('x509', '-in', path, '-noout')
 basic = b'CA:TRUE, pathlen:0' if ca else b'CA:FALSE'
 _require(_openssl(*args, '-subject', '-nameopt', 'RFC2253').strip() == ('subject=CN=' + cn).encode()
   and _openssl(*args, '-pubkey') == public
   and _openssl(*args, '-ext', 'basicConstraints').splitlines()[-1].strip() == basic
   and _openssl(*args, '-ext', 'extendedKeyUsage').splitlines()[-1].strip()
   == b'TLS Web Server Authentication', 'INVALID_SERVER_CERT')
 return sha256(_openssl('x509', '-in', path, '-outform', 'DER')).hexdigest()
def _issue(root, role, kind, host):
 cn = 'xj-model-intake-' + role + '-server'
 folder = root / (role + '-server-v1')
 ca = root / (role + '-server-ca-v1')
 key, csr, leaf = (folder / name for name in ('server.key', 'server.csr', 'server.crt'))
 san = kind + ':' + host
 if not os.path.lexists(folder):
  with TemporaryDirectory(dir=root) as tmp:
   stage = Path(tmp) / 'request'
   _new(stage, cn, san)
   _publish(stage, folder)
 original = _directory(folder), _file(key, True), _file(csr)
 public = _public_key(key)
 args = ('req', '-in', csr, '-noout')
 _openssl(*args, '-verify', verify_request=True)
 _require(_openssl(*args, '-subject', '-nameopt', 'RFC2253').strip() == ('subject=CN=' + cn).encode()
   and _openssl(*args, '-pubkey') == public, 'INVALID_SERVER_CSR')
 names = re.findall(r'X509v3 Subject Alternative Name:[^\n]*\n[ \t]+([^\n]+)',
     _openssl(*args, '-text').decode('ascii'))
 _require(len(names) == 1, 'SERVER_SAN_REQUIRED')
 _san(names[0].strip(), kind, host)
 issued = os.path.lexists(leaf)
 if not os.path.lexists(ca):
  _require(not issued, 'SERVER_CA_MISSING')
  with TemporaryDirectory(dir=root) as tmp:
   stage = Path(tmp) / 'authority'
   _new(stage, cn + '-ca')
   _publish(stage, ca)
 ca_key, ca_cert = ca / 'ca.key', ca / 'ca.crt'
 original_ca = _directory(ca), _file(ca_key, True), _file(ca_cert)
 signer = _public_key(ca_key)
 _require(signer != public, 'SERVER_CA_NOT_INDEPENDENT')
 ca_sha = _cert(ca_cert, cn + '-ca', signer, True)
 _openssl('verify', '-trusted', ca_cert, '-x509_strict', '-check_ss_sig', ca_cert)
 def verify(path):
  before = _file(path)
  pin = _cert(path, cn, public)
  names = _openssl('x509', '-in', path, '-noout', '-ext', 'subjectAltName').decode().splitlines()
  _require(len(names) == 2, 'SERVER_SAN_REQUIRED')
  _san(names[1].strip(), kind, host)
  _openssl('verify', '-trusted', ca_cert, '-x509_strict', '-purpose', 'sslserver',
    '-verify_ip' if kind == 'IP' else '-verify_hostname', host, path)
  _require(before == _file(path) and original == (_directory(folder), _file(key, True), _file(csr))
    and original_ca == (_directory(ca), _file(ca_key, True), _file(ca_cert)), 'SERVER_SOURCE_DRIFT')
  return pin
 if not issued:
  with TemporaryDirectory(dir=folder) as tmp:
   config, stage = Path(tmp) / 'server.cnf', Path(tmp) / 'server.crt'
   config.write_text('[server]\nbasicConstraints=critical,CA:FALSE\n'
       'keyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n'
       'subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid:always\n'
       'subjectAltName=' + san + '\n', encoding='ascii')
   _openssl('x509', '-req', '-in', csr, '-sha256', '-days', '365', '-CA', ca_cert,
     '-CAkey', ca_key, '-set_serial', _serial(), '-extfile', config,
     '-extensions', 'server', '-out', stage)
   stage.chmod(0o600)
   verify(stage)
   _sync(stage)
   _publish(stage, leaf)
 return dict(role=role, created=not issued, server_sha256=verify(leaf), ca_sha256=ca_sha)
def issue(root, role, host):
 kind, host = _name(host)
 root = Path(root)
 _require((root == Path('/var/lib/xj-model-intake-pki')) == (os.geteuid() == 0)
   and role in ('uk-status', 'sh-scope'), 'LOCAL_SERVER_ROLE_REQUIRED')
 identity = _directory(root)
 fd = os.open(root, os.O_DIRECTORY | os.O_NOFOLLOW | os.O_RDONLY | os.O_CLOEXEC)
 try:
  fcntl.flock(fd, fcntl.LOCK_EX)
  _require(identity == _directory(root) and os.path.samestat(os.fstat(fd), root.lstat()), 'PKI_ROOT_CHANGED')
  return _issue(root, role, kind, host)
 finally:
  os.close(fd)
addr=ip_address(os.environ['XJ_SITE_IPV4'])
_require(addr.version==4 and addr.is_global,'PUBLIC_IPV4_REQUIRED')
issue(Path('/var/lib/xj-model-intake-pki'),'sh-scope',os.environ['XJ_SITE_IPV4'])
PY
