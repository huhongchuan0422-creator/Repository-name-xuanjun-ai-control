export function createAliyunSmsTransport({ client, SendSmsRequest, signName, templateCodes }) {
  if (!signName || !['submissionCode', 'staffTodo', 'parentReply'].every(purpose => /^SMS_[0-9]+$/.test(templateCodes?.[purpose] ?? ''))) {
    throw new TypeError('Missing SMS signature or template configuration');
  }
  return async function send({ phone, purpose, code }) {
    if (!/^1[3-9]\d{9}$/.test(phone) || !Object.hasOwn(templateCodes, purpose)) {
      throw new TypeError('Invalid SMS recipient or purpose');
    }

    const request = {
      phoneNumbers: phone,
      signName,
      templateCode: templateCodes[purpose],
    };
    if (purpose === 'submissionCode') {
      if (typeof code !== 'string' || !/^\d{6}$/.test(code)) {
        throw new TypeError('Invalid verification code');
      }
      request.templateParam = JSON.stringify({ code });
    }

    const response = await client.sendSms(new SendSmsRequest(request));
    return { ok: response?.body?.code === 'OK' };
  };
}
