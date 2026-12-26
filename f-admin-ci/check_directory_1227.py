"""Exercise directory write semantics without loading private host configuration."""
import ast
import contextlib, secrets
import copy
import hashlib
import json
from pathlib import Path
import re


source = Path(__file__).with_name('community_center_communities.py')
implementation, = [
    definition for definition in ast.parse(source.read_bytes()).body
    if isinstance(definition, ast.ClassDef)
    and any(getattr(method, 'name', None) == 'save_platform_community' for method in definition.body)
]
scope = dict(re=re, json=json, hashlib=hashlib, canonical=lambda value: json.dumps(value).encode(),
             CHANNEL='directory', community_route=lambda _path: lambda function: function,
             text=lambda value, _limit: value.strip())
scope['secrets']=secrets
helpers=[n for n in ast.parse(source.read_bytes()).body if isinstance(n,ast.FunctionDef) and n.name in ('text','community_description','community_contact_fields')]
assert {n.name for n in helpers}=={'text','community_contact_fields'}
exec(compile(ast.Module(body=helpers+[implementation], type_ignores=[]), str(source), 'exec'), scope)

reference = 'co_' + 'a' * 32
records = {reference: dict(id=reference, tenant='tenant', owner='root', name='原社区',
                description='原介绍', state='APPROVED', version=1, opinion='', onboarding_enabled=True)}


class CenterFixture:
    class Rows(list):
        def fetchall(self):
            return self

    def __init__(self):
        self.db = self

    def now(self):
        return 10

    def tx(self):
        return contextlib.nullcontext()

    def limit(self, *_):
        pass

    def decrypt(self, payload, _):
        return payload

    def execute(self, *_):
        return self.Rows((key, json.dumps(value)) for key, value in records.items())

    def audit(self, *_):
        pass


service = object.__new__(scope[implementation.name])
service.center = CenterFixture()
grant = dict(user_id='root', project='project', tenant='tenant', role='PLATFORM_OWNER')
service.authorize = lambda *_: grant
service.read = lambda _, key: copy.deepcopy(records[key])
service.write = lambda _, record, __: records.__setitem__(record['id'], record)


def dispatch(operation, **params):
    return service.dispatch('test', 'test', dict(workspace='directory', operation=operation, params=params))


def change(operation, version, mode, **params):
    return dispatch(operation, community_id=reference, expected_version=version, mode=mode, **params)


def listing(status):
    return dispatch('list', after_id='', status=status)['records']


def assert_rejected(error_type, operation):
    try:
        operation()
    except error_type:
        return
    raise AssertionError('Unauthorized or stale operation was accepted')


assert change('platform_save', 1, 'rename', name='新社区')['name'] == '新社区'
assert records[reference]['state'] == 'APPROVED'
assert records[reference]['description'] == '原介绍'
assert change('platform_pause', 2, 'archive')['directory_archived'] is True
assert not listing('MANAGED') and len(listing('ALL')) == len(listing('ARCHIVED')) == 1
assert records[reference]['state'] == 'PAUSED' and records[reference]['onboarding_enabled'] is False
assert_rejected(ValueError, lambda: change('platform_pause', 2, 'restore'))
assert_rejected(ValueError, lambda: dispatch('review', community_id=reference, expected_version=3,
                                             decision='APPROVED', opinion=''))
grant['role'] = 'PLATFORM_REVIEWER'
assert_rejected(PermissionError, lambda: change('platform_pause', 3, 'restore'))
grant['role'] = 'PLATFORM_OWNER'
assert change('platform_pause', 3, 'restore')['directory_archived'] is False
assert len(listing('MANAGED')) == 1 and not listing('ARCHIVED')
assert change('platform_save', 4, 'rename', name='恢复后改名')['state'] == 'PAUSED'
print('Passed: rename, recoverable removal, historical read, stale writes, review and permission checks')

params=dict(name='新增测试目录',description='明细',contact_name='样本',contact_phone='010-00000000',expected_version=0,community_id='')
created=dispatch('platform_save',**params)
assert created['contact_name']=='样本' and created['contact_phone']=='010-00000000' and created['state']=='APPROVED'
assert_rejected(ValueError,lambda:dispatch('platform_save',**params))
assert_rejected(ValueError,lambda:dispatch('platform_save',**dict(params,name='测试新目录',contact_phone='00')))
grant['role']='PLATFORM_REVIEWER'
assert_rejected(PermissionError,lambda:dispatch('platform_save',**dict(params,name='其他')))
assert len(records)==2
print('DIRECTORY_ISOLATED_PROOF')

grant['role']='PLATFORM_OWNER'
try:
    result=dispatch('platform_save',**dict(params,name='多行介绍',description='第1行\n第2行'))
    assert result.get('description')=='第1行\n第2行'
    print('DESCRIPTION_LF_OK')
except ValueError as e:
    if str(e)!='INVALID_COMMUNITY_TEXT':raise
    print('DESCRIPTION_LF_REJECTED')
