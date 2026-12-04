"""Manage an owner-only TEST_ONLY identity fixture interactively.

This is not a production account system.  A deployment must replace the
verifier with the existing unified identity provider.
"""
from __future__ import print_function

import argparse
import fcntl
import getpass
import json
import os
import stat
import tempfile

from task_center_session_auth import password_hash


def main(argv=None):
    parser=argparse.ArgumentParser()
    parser.add_argument('--output',required=True)
    parser.add_argument('--tenant',required=True)
    parser.add_argument('--username',required=True)
    parser.add_argument('--principal',required=True)
    parser.add_argument('--roles')
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--append',action='store_true',
      help='add a distinct TEST_ONLY subject to an existing owner-only file')
    mode.add_argument('--rotate-password',action='store_true',
      help='replace only the password of a matching enabled TEST_ONLY subject')
    args=parser.parse_args(argv)
    if args.rotate_password and args.roles is not None:
        parser.error('--roles cannot be used with --rotate-password')
    target=os.path.realpath(args.output)
    first=getpass.getpass('TEST_ONLY password: ')
    second=getpass.getpass('Repeat password: ')
    if first!=second:raise ValueError('PASSWORD_CONFIRMATION_MISMATCH')
    encoded=password_hash(first)
    os.makedirs(os.path.dirname(target),exist_ok=True)
    lock=os.open(target+'.lock',os.O_CREAT|os.O_RDWR|os.O_NOFOLLOW,0o600)
    try:
        info=os.fstat(lock)
        if not stat.S_ISREG(info.st_mode) or info.st_uid!=os.geteuid() or info.st_mode & 0o077:
            raise ValueError('INSECURE_IDENTITY_LOCK')
        fcntl.flock(lock,fcntl.LOCK_EX)
        write_identity(target,args,encoded)
    finally:
        os.close(lock)
    state='PASSWORD_ROTATED' if args.rotate_password else 'CREATED'
    print(json.dumps({'state':state,'path':target,'mode':'0600',
      'identity_kind':'TEST_ONLY_FIXTURE'},sort_keys=True))
    return 0


def write_identity(target,args,encoded):
    body={'users':{}}
    if os.path.exists(target):
        if not (args.append or args.rotate_password):
            raise ValueError('REFUSE_OVERWRITE_IDENTITY_FILE')
        info=os.stat(target)
        if (not os.path.isfile(target) or info.st_uid!=os.geteuid() or
                info.st_mode & 0o077):
            raise ValueError('INSECURE_IDENTITY_FILE')
        with open(target) as stream:body=json.load(stream)
        if not isinstance(body,dict) or set(body)!={'users'} or not isinstance(body['users'],dict):
            raise ValueError('INVALID_IDENTITY_FILE')
    if args.rotate_password:
        entry=body['users'].get(args.username)
        if not isinstance(entry,dict) or entry.get('enabled') is not True:
            raise ValueError('ENABLED_TEST_IDENTITY_REQUIRED')
        if (entry.get('tenant_id'),entry.get('principal_id'))!=(args.tenant,args.principal):
            raise ValueError('TEST_IDENTITY_BINDING_MISMATCH')
        entry['password_hash']=encoded
    else:
        role_csv=args.roles if args.roles is not None else 'TASK_CENTER_ADMIN,TASK_EXECUTOR'
        roles=sorted(set(x.strip() for x in role_csv.split(',') if x.strip()))
        if not roles:raise ValueError('ROLE_REQUIRED')
        if args.username in body['users']:raise ValueError('IDENTITY_ALREADY_EXISTS')
        body['users'][args.username]={'password_hash':encoded,
          'tenant_id':args.tenant,'principal_id':args.principal,'roles':roles,
          'enabled':True}
    parent=os.path.dirname(target)
    descriptor,temp=tempfile.mkstemp(prefix='.identity-',dir=parent)
    try:
        os.fchmod(descriptor,0o600)
        with os.fdopen(descriptor,'w') as stream:
            json.dump(body,stream,sort_keys=True,separators=(',',':'))
            stream.write('\n');stream.flush();os.fsync(stream.fileno())
        os.replace(temp,target)
    except Exception:
        try:os.unlink(temp)
        except OSError:pass
        raise


if __name__=='__main__':raise SystemExit(main())
