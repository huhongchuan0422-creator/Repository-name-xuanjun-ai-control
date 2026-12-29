import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { createAliyunSmsTransport } from './aliyun-sms-transport.mjs';
import { createSubmissionSms } from './submission-sms.mjs';

const { NC_SMS_DB_PATH, NC_SMS_SECRET_FILE } = process.env;
if (!NC_SMS_DB_PATH || !NC_SMS_SECRET_FILE) {
  throw new Error('SMS database path and verification secret file are required');
}

const secret = readFileSync(NC_SMS_SECRET_FILE);
const [{ default: smsSdk }, { default: openApi }, { default: credentials }] = await Promise.all([
  import('@alicloud/dysmsapi20170525'),
  import('@alicloud/openapi-client'),
  import('@alicloud/credentials'),
]);
const client = new smsSdk.default(new openApi.Config({
  credential: new credentials.default(),
  endpoint: 'dysmsapi.aliyuncs.com',
  connectTimeout: 3000,
  readTimeout: 5000,
}));

const sendSms = createAliyunSmsTransport({
  client,
  SendSmsRequest: smsSdk.SendSmsRequest,
  signName: process.env.NC_SMS_SIGN_NAME,
  templateCodes: {
    submissionCode: process.env.NC_SMS_TEMPLATE_SUBMISSION,
    staffTodo: process.env.NC_SMS_TEMPLATE_STAFF,
    parentReply: process.env.NC_SMS_TEMPLATE_REPLY,
  },
});
const db = new DatabaseSync(NC_SMS_DB_PATH);
db.exec('PRAGMA busy_timeout = 3000');

export const { issuer, send, verify, notify } = createSubmissionSms({ db, sendSms, secret });
export function sendStaffTodo({ phone }) {
  return sendSms({ phone, purpose: 'staffTodo' });
}
