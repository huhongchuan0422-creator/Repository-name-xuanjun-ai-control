#!/usr/bin/bash
set -eu
umask 077
test "$(id -u)" = 0
/usr/bin/python3.11 -IB - <<'PY'
"""Public trust handoff for a single already-issued intake site (Linux).

Only the four fixed certificate names are opened. No enumeration, issuance,
publishing, logging or network. The caller authenticates the delivery and pins
the digest of the complete returned byte string before accepting the peer.
"""
from contextlib import ExitStack
import fcntl
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import stat
import subprocess


_SITES = {'sh': {'client':'sh-status','server':'sh-scope'},
          'uk': {'client':'uk-scope','server':'uk-status'}}
_ROOT = Path('/var/lib/xj-model-intake-pki')
_LIMIT = 65536


def _require(ok):
    if not ok:
        raise PermissionError('INVALID_INTAKE_PUBLIC_MATERIAL')


def _roles(site):
    _require(type(site) is str and site in _SITES)
    return _SITES[site]


def _tool(data,*args,pass_fds=()):
    result = subprocess.run(['/usr/bin/openssl',*args], input=data,
                            stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,
                            env={'LC_ALL':'C','PATH':'/usr/bin:/bin'},
                            pass_fds=pass_fds,timeout=15,check=False)
    _require(result.returncode==0)
    return result.stdout


def _certificate(data,kind,role,ca):
    # Reject appended blocks, comments and bytes hidden after the certificate.
    _require(0<len(data)<=_LIMIT and data.startswith(b'-----BEGIN CERTIFICATE-----\n'))
    _require(_tool(data,'x509','-outform','PEM')==data)
    name='xj-model-intake-'+role+'-'+kind+('-ca' if ca else '')
    _require(_tool(data,'x509','-noout','-subject','-nameopt','RFC2253').strip()
             == ('subject=CN='+name).encode())
    for field,expected in (
            ('basicConstraints',b'CA:TRUE, pathlen:0' if ca else b'CA:FALSE'),
            ('extendedKeyUsage',b'TLS Web Client Authentication' if kind=='client'
             else b'TLS Web Server Authentication')):
        lines=_tool(data,'x509','-noout','-ext',field).splitlines()
        _require(lines and lines[-1].strip()==expected)


def _verify(ca,kind,leaf=None):
    # Verify the same bytes we export; never reopen a path for OpenSSL.
    fd=os.memfd_create('intake-public-ca',os.MFD_CLOEXEC)
    try:
        _require(os.write(fd,ca)==len(ca))
        os.lseek(fd,0,os.SEEK_SET)
        purpose=() if leaf is None else ('-purpose','sslclient' if kind=='client' else 'sslserver')
        _tool(ca if leaf is None else leaf,'verify','-trusted','/proc/self/fd/'+str(fd),
              '-x509_strict','-check_ss_sig',*purpose,pass_fds=(fd,))
    finally:
        os.close(fd)


def _encode(value):
    return json.dumps(value,sort_keys=True,separators=(',',':'),allow_nan=False).encode('ascii')


def validate(data,site):
    """Validate canonical public structure/purpose, not sender identity or leaf possession."""
    roles=_roles(site)
    _require(type(data) is bytes and 0<len(data)<=3*_LIMIT)
    try:
        obj=json.loads(data.decode('ascii'))
        _require(type(obj) is dict and set(obj)==set(roles) and data==_encode(obj))
        for kind,role in roles.items():
            row=obj[kind]
            _require(type(row) is dict and set(row)=={'role','ca_pem','leaf_sha256'}
                     and row['role']==role and type(row['ca_pem']) is str
                     and type(row['leaf_sha256']) is str
                     and re.fullmatch('[0-9a-f]{64}',row['leaf_sha256']))
            ca=row['ca_pem'].encode('ascii')
            _certificate(ca,kind,role,True)
            _verify(ca,kind)
        _require(obj['client']['leaf_sha256']!=obj['server']['leaf_sha256'])
        return obj
    except (ValueError,RecursionError,UnicodeError):
        raise PermissionError('INVALID_INTAKE_PUBLIC_MATERIAL') from None


def bundle(root,site):
    """Return canonical JSON bytes for the original issue_client/issue_server tree."""
    roles=_roles(site)
    root=Path(root)
    _require(root.is_absolute() and root.resolve(strict=True)==root
             and (root==_ROOT)==(os.geteuid()==0))
    with ExitStack() as cleanup:
        watched=[]
        def opened(name,parent=None,*,directory=False):
            flags=os.O_RDONLY|os.O_CLOEXEC|os.O_NOFOLLOW|os.O_NONBLOCK
            fd=os.open(name,flags|(os.O_DIRECTORY if directory else 0),dir_fd=parent)
            cleanup.callback(os.close,fd)
            info=os.fstat(fd)
            _require(info.st_uid==os.geteuid())
            if directory:
                _require(stat.S_ISDIR(info.st_mode) and stat.S_IMODE(info.st_mode)==0o700)
            else:
                _require(stat.S_ISREG(info.st_mode) and info.st_nlink==1 and
                         not info.st_mode & 0o022 and 0<info.st_size<=_LIMIT)
            watched.append((name,parent,info))
            return fd

        base=opened(root,directory=True)
        fcntl.flock(base,fcntl.LOCK_SH|fcntl.LOCK_NB)
        def read(folder,filename):
            fd=opened(filename,opened(folder,base,directory=True))
            with os.fdopen(fd,'rb',closefd=False) as stream:
                raw=stream.read(_LIMIT+1)
            _require(len(raw)==os.fstat(fd).st_size)
            return raw

        result={}
        for kind,role in roles.items():
            prefix=role+'-'+kind
            ca=read(prefix+'-ca-v1','ca.crt')
            leaf=read(prefix+'-v1',kind+'.crt')
            _certificate(ca,kind,role,True)
            _certificate(leaf,kind,role,False)
            _verify(ca,kind,leaf)
            pin=sha256(_tool(leaf,'x509','-outform','DER')).hexdigest()
            result[kind]=dict(role=role,ca_pem=ca.decode('ascii'),leaf_sha256=pin)
        _require(result['client']['leaf_sha256']!=result['server']['leaf_sha256'])
        for name,parent,prior in watched:
            now=os.stat(name,dir_fd=parent,follow_symlinks=False)
            _require(os.path.samestat(now,prior) and now.st_size==prior.st_size
                     and now.st_mtime_ns==prior.st_mtime_ns and now.st_ctime_ns==prior.st_ctime_ns)
        return _encode(result)

import tempfile
remote='uk'
pin='cb269bb91bcbb2f3c6203322d076450336f000279d96600ddc29809749a8a42d'
src=Path('/var/tmp')/('xj-peer-'+pin+'.json')
fd=os.open(src,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
with os.fdopen(fd,'rb') as f:
    m=os.fstat(fd)
    _require(stat.S_ISREG(m.st_mode) and m.st_nlink==1 and m.st_size==1578)
    data=f.read(1579)
_require(sha256(data).hexdigest()==pin)
peer=validate(data,remote)
local=validate(bundle(_ROOT,'sh'),'sh')
for k in peer:
    _require(peer[k]['leaf_sha256']!=local[k]['leaf_sha256'])
files={'trust.json':data}
for k in peer:
    files[peer[k]['role'].split('-')[1]+'.ca']=peer[k]['ca_pem'].encode('ascii')
target=_ROOT/('peer-'+remote+'-'+pin)
if not os.path.lexists(target):
    with tempfile.TemporaryDirectory(dir=_ROOT) as td:
        d=Path(td)/'peer'
        d.mkdir(mode=0o700)
        for k,v in files.items():
            with (d/k).open('xb') as f:
                f.write(v)
                f.flush()
                os.fsync(f.fileno())
        os.rename(d,target)
        parent=os.open(_ROOT,os.O_RDONLY|os.O_DIRECTORY)
        os.fsync(parent)
        os.close(parent)
_require(target.resolve(strict=True)==target and target.stat().st_uid==0)
for k,v in files.items():
    p=target/k
    _require(p.resolve(strict=True)==p and p.stat().st_uid==0 and p.read_bytes()==v)
PY
