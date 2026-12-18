#!/usr/bin/env bash
set -euo pipefail
python3 - <<'NHWW_INSTALL'
import base64
import fcntl
import gzip
import hashlib
import json
import os
import re
import subprocess
import tempfile
import time
from pathlib import Path

active = Path('/opt/nhww/current')
root = active.resolve(strict=True)
original = {}
changes = {}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(url):
    return subprocess.check_output([
        'curl', '-fsS', '--max-time', '8', '--resolve',
        'xuanjunai.xin:443:127.0.0.1', 'https://xuanjunai.xin/nhww/' + url,
    ])


def write(name, data):
    target = root / name
    info = target.stat()
    fd, path = tempfile.mkstemp(prefix='.nhww-', suffix=target.suffix, dir=target.parent)
    temporary = Path(path)
    try:
        with os.fdopen(fd, 'wb') as handle:
            handle.write(data)
            os.fchown(handle.fileno(), info.st_uid, info.st_gid)
            os.fchmod(handle.fileno(), info.st_mode & 0o777)
            os.fsync(handle.fileno())
        os.replace(temporary, target)
    finally:
        temporary.unlink(missing_ok=True)


def restart():
    subprocess.run(['systemctl', 'restart', 'nhww.service'], check=True, timeout=35)
    for attempt in range(10):
        try:
            read('api/health')
            return
        except subprocess.CalledProcessError:
            if attempt == 9:
                raise
            time.sleep(1)


with open('/run/lock/nhww-fifth-workflow.lock', 'w') as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    scope = {}
    exec('"""Attach parent reply notices to the existing transactional WeChat queue."""\ndef replace_once(source, old, new):\n    assert source.count(old) == 1, old\n    return source.replace(old, new)\n\n\ndef patch_notices(source):\n    edits = [\n        ("[\'todo\',\'closed\']", "[\'todo\',\'closed\',\'parent-reply\']"),\n        ("env[kind===\'todo\'?\'NC_WECHAT_NOTICE_TODO\':\'NC_WECHAT_NOTICE_CLOSED\']", "env[{\'todo\':\'NC_WECHAT_NOTICE_TODO\',\'closed\':\'NC_WECHAT_NOTICE_CLOSED\',\'parent-reply\':\'NC_WECHAT_NOTICE_PARENT_REPLY\'}[kind]]"),\n        ("commit(c,eventKey,plan,before,after){", """commit(c,eventKey,plan,before,after,parentReply=false){\n  if(parentReply&&c.ownerId)record(c,\'first-public-reply\',\'parent-reply\',[0]);"""),\n        ("[\'caseId\',\'category\',\'stage\',\'time\'].includes(field)", "[\'caseId\',\'category\',\'stage\',\'time\',\'submittedAt\'].includes(field)"),\n        (" function summary(c){", """ function publishedCase(row){\n  const doc=db.prepare("SELECT json FROM docs WHERE name=\'cases\'").get();\n  return JSON.parse(doc?.json||\'[]\').find(item=>item.id===row.case_id);\n }\n function noticeRecipient(row){\n  if(row.kind===\'parent-reply\'){\n   const item=publishedCase(row);\n   if(!item?.ownerId)return null;\n   const identity=db.prepare("SELECT external_id AS openid FROM public_subjects WHERE id=? AND provider=\'wechat\' AND issuer=?").get(item.ownerId,appid);\n   return identity?{...identity,submittedAt:item.createdAt}:null;\n  }\n  if(!people().some(person=>person.accountId===row.account_id))return null;\n  return db.prepare(\'SELECT openid FROM staff_wechat_binding WHERE account_id=? AND appid=?\').get(row.account_id,appid);\n }\n function summary(c){"""),\n        ("""    if(!people().some(p=>p.accountId===row.account_id)){write(\'ineligible\',row.id);continue;}\n    const recipient=db.prepare(\'SELECT openid FROM staff_wechat_binding WHERE account_id=? AND appid=?\').get(row.account_id,appid);""",\n         """    if(row.kind!==\'parent-reply\'&&!people().some(p=>p.accountId===row.account_id)){write(\'ineligible\',row.id);continue;}\n    const recipient=noticeRecipient(row);"""),\n        ("if(!people().some(p=>p.accountId===row.account_id)||!canNotifyCurrent(row))", "if((row.kind!==\'parent-reply\'&&!people().some(p=>p.accountId===row.account_id))||!canNotifyCurrent(row))"),\n        ("const matching=db.prepare(\'SELECT 1 FROM staff_wechat_binding WHERE account_id=? AND appid=? AND openid=?\').get(row.account_id,appid,recipient.openid);",\n         "const matching=noticeRecipient(row)?.openid===recipient.openid;"),\n        ("     const fields={caseId:row.case_id,category:row.category,stage:row.stage,time:new Intl.DateTimeFormat(\'sv-SE\',{timeZone:\'Asia/Shanghai\',dateStyle:\'short\',timeStyle:\'short\'}).format(row.created)};", """     const calendar=new Intl.DateTimeFormat(\'sv-SE\',{timeZone:\'Asia/Shanghai\',dateStyle:\'short\',timeStyle:\'short\'});\n     const fields={caseId:row.case_id,category:row.category,stage:row.stage,time:calendar.format(row.created)};\n     if(Number.isFinite(recipient.submittedAt))fields.submittedAt=calendar.format(recipient.submittedAt);\n     if(Object.values(cfg.fields).some(field=>fields[field]===undefined)){\n      write(\'failed\',row.id,\'missing-template-field\');\n      continue;\n     }"""),\n        ("""     const target=new URL(prefix+\'/teacher.html\',origin);\n     target.searchParams.set(\'api\',\'1\');\n     target.searchParams.set(row.kind===\'closed\'?\'ccCase\':\'noticeCase\',row.case_id);""",\n         """     const parent=row.kind===\'parent-reply\';\n     const target=new URL(prefix+(parent?\'/parent.html\':\'/teacher.html\'),origin);\n     target.searchParams.set(\'api\',\'1\');\n     if(parent)target.hash=\'p=P03\';\n     else target.searchParams.set(row.kind===\'closed\'?\'ccCase\':\'noticeCase\',row.case_id);"""),\n    ]\n    for old, new in edits:\n        source = replace_once(source, old, new)\n    return source\n\n\ndef patch_server(source):\n    source = replace_once(source, " return Boolean(c&&(row.kind===\'closed\'?", """ if(row.kind===\'parent-reply\')return Boolean(c&&!c.archivedAt&&c.reply&&replyVisible(c));\n return Boolean(c&&(row.kind===\'closed\'?""")\n    source = replace_once(source, "ccPlan,beforeNotice,activeNoticeRecipients(c));", "ccPlan,beforeNotice,activeNoticeRecipients(c),!wasVisible&&replyVisible(c)&&Boolean(c.reply));")\n    return replace_once(source, """beforeStage===c.stage&&beforeNode===c.flowCursor?beforeNotice:[],\n    activeNoticeRecipients(c));""", """beforeStage===c.stage&&beforeNode===c.flowCursor?beforeNotice:[],\n    activeNoticeRecipients(c),!wasVisible&&replyVisible(c)&&Boolean(c.reply));""")\n',scope)
    for name,transform in [('backend/case-notices.mjs','patch_notices'),('backend/server.mjs','patch_server')]:
        original[name]=(root/name).read_bytes()
        changes[name]=scope[transform](original[name].decode()).encode()
        with tempfile.NamedTemporaryFile(suffix='.mjs') as candidate:
            candidate.write(changes[name])
            candidate.flush()
            subprocess.run(['node','--check',candidate.name],check=True)
    backup = Path(tempfile.mkdtemp(prefix='nhww-fifth-workflow-', dir='/var/backups'))
    for name, data in original.items():
        target = backup / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    applied = []
    try:
        for name, data in changes.items():
            assert active.resolve(strict=True) == root and (root / name).read_bytes()==original[name], name
            write(name, data)
            applied.append(name)
        restart()
        for name,data in changes.items():
            assert (root/name).read_bytes()==data, name
    except BaseException:
        for name in reversed(applied):
            if (root / name).read_bytes() == changes[name]:
                write(name, original[name])
        if any(n.startswith('backend/') for n in applied):
            restart()
        raise
    print('NHWW_PARENT_WECHAT_QUEUE_OK',str(backup))

NHWW_INSTALL
