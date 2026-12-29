import { createHmac, randomInt, timingSafeEqual } from 'node:crypto';

const phonePattern = /^1[3-9][0-9]{9}$/;
const validity = 5 * 60 * 1000;
const cooldown = 60 * 1000;

export function createSubmissionSms({ db, sendSms, secret, now = Date.now }) {
  if (!secret || Buffer.byteLength(secret) < 32) throw new Error('SMS verification secret is missing or too short');
  db.exec(`CREATE TABLE IF NOT EXISTS submission_sms_codes (
    phone_key TEXT PRIMARY KEY, digest TEXT NOT NULL, issued_at INTEGER NOT NULL,
    attempts INTEGER NOT NULL, state TEXT NOT NULL
  )`);

  const digest = (scope, value) => createHmac('sha256', secret).update(scope).update('\0').update(value).digest('hex');
  const removeExpired = db.prepare('DELETE FROM submission_sms_codes WHERE issued_at <= ?');
  const reserve = db.prepare(`INSERT INTO submission_sms_codes VALUES (?, ?, ?, 0, 'pending')
    ON CONFLICT(phone_key) DO UPDATE SET digest=excluded.digest, issued_at=excluded.issued_at,
      attempts=0, state='pending' WHERE submission_sms_codes.issued_at <= ?`);
  const finishSend = db.prepare(`UPDATE submission_sms_codes SET state = ?
    WHERE phone_key = ? AND digest = ? AND issued_at = ? AND state = 'pending'`);
  const claimAttempt = db.prepare(`UPDATE submission_sms_codes SET attempts = attempts + 1
    WHERE phone_key = ? AND issued_at > ? AND attempts < 5 AND state = 'ready' RETURNING digest, issued_at`);
  const consume = db.prepare(`UPDATE submission_sms_codes SET state = 'used'
    WHERE phone_key = ? AND digest = ? AND issued_at = ? AND state = 'ready'`);

  return {
    issuer: 'nhww-aliyun-sms',
    async send({ phone }) {
      if (!phonePattern.test(phone)) return { ok: false };
      const issuedAt = now();
      const key = digest('phone', phone);
      const code = String(randomInt(1_000_000)).padStart(6, '0');
      const proof = digest(key, code);
      removeExpired.run(issuedAt - validity);
      if (!reserve.run(key, proof, issuedAt, issuedAt - cooldown).changes) return { ok: false };

      let ready = false;
      try {
        ready = (await sendSms({ phone, code, purpose: 'submissionCode' }))?.ok === true;
      } finally {
        const result = finishSend.run(ready ? 'ready' : 'failed', key, proof, issuedAt);
        ready = ready && Boolean(result.changes);
      }
      return { ok: ready };
    },
    async verify({ phone, code }) {
      if (!phonePattern.test(phone) || typeof code !== 'string' || !/^\d{6}$/.test(code)) return { verified: false };
      const key = digest('phone', phone);
      const attempt = claimAttempt.get(key, now() - validity);
      if (!attempt || !timingSafeEqual(Buffer.from(attempt.digest, 'hex'), Buffer.from(digest(key, code), 'hex'))) {
        return { verified: false };
      }
      return consume.run(key, attempt.digest, attempt.issued_at).changes
        ? { verified: true, phone }
        : { verified: false };
    },
    notify({ phone }) {
      return sendSms({ phone, purpose: 'parentReply' });
    },
  };
}
