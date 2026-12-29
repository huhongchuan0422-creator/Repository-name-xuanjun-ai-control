import assert from 'node:assert/strict';
import { test } from 'node:test';
import { DatabaseSync } from 'node:sqlite';
import { createAliyunSmsTransport } from './aliyun-sms-transport.mjs';
import { createSubmissionSms } from './submission-sms.mjs';

test('code verification and notifications route to three distinct templates', async () => {
  const messages = [];
  const phone = '13900000000';
  const templateCodes = { submissionCode: 'SMS_1', staffTodo: 'SMS_2', parentReply: 'SMS_3' };
  const sendSms = createAliyunSmsTransport({
    signName: '测试签名',
    templateCodes,
    SendSmsRequest: class { constructor(data) { Object.assign(this, data); } },
    client: { async sendSms(request) { messages.push(request); return { body: { code: 'OK' } }; } },
  });
  const db = new DatabaseSync(':memory:');
  try {
    const otp = createSubmissionSms({ db, sendSms, secret: Buffer.alloc(32, 1) });
    assert.deepEqual(await otp.send({ phone }), { ok: true });
    assert.deepEqual(await otp.send({ phone }), { ok: false });
    const { code } = JSON.parse(messages[0].templateParam);
    assert.deepEqual(await otp.verify({ phone, code }), { verified: true, phone });
    assert.deepEqual(await otp.verify({ phone, code }), { verified: false });
    await sendSms({ phone, purpose: 'staffTodo' });
    await otp.notify({ phone });
    assert.deepEqual(messages.map(message => message.templateCode), Object.values(templateCodes));
  } finally {
    db.close();
  }
});
