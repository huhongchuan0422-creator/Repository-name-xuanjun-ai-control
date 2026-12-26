'use strict';

const fields = ['phone','address','business_hours','description','latitude','longitude'];
const limits = {phone:24,address:120,business_hours:100,description:500};
const id = value => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const version = value => Number.isSafeInteger(value) && value >= 0;
const object = value => value && typeof value === 'object' && !Array.isArray(value);
const has = (obj,key) => Object.prototype.hasOwnProperty.call(obj,key);
const exact = (obj,keys) => Object.keys(obj).length === keys.length && keys.every(k=>has(obj,k));
const invalid = message => {throw Error(message);};

function draft(value) {
  if (!object(value) || Object.keys(value).some(k=>!fields.includes(k))) invalid('请核对公开资料');
  const result = {};
  for (const field of fields) {
    if (!has(value,field)) continue;
    if (typeof value[field] !== 'string') invalid('请核对公开资料');
    const raw = value[field];
    if (/[\x00-\x1f\x7f-\x9f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]/.test(raw)) invalid('公开资料请使用单行文字，不含控制字符');
    const text = raw.trim();
    if (!text) continue;
    if (has(limits,field)) {
      if (Array.from(text).length > limits[field]) invalid('公开资料超过字数限制');
      result[field] = text;
    } else {
      if (!/^[+-]?(?:\d+(?:\.\d+)?|\.\d+)$/.test(text)) invalid('经纬度请填写十进制数字');
      result[field] = Number(text);
    }
  }
  if (result.phone && (!/^\+?[0-9 ()-]+$/.test(result.phone) || !/^[0-9]{7,15}$/.test(result.phone.replace(/\D/g,'')))) {
    invalid('请填写含 7 到 15 位数字的公开电话');
  }
  if (has(result,'latitude') || has(result,'longitude')) {
    if (!result.address) invalid('请先填写公开门店地址');
    if (!Number.isFinite(result.latitude) || !Number.isFinite(result.longitude) ||
        Math.abs(result.latitude)>90 || Math.abs(result.longitude)>180 || (!result.latitude && !result.longitude)) {
      invalid('请同时填写有效的纬度和经度');
    }
  }
  if (!Object.keys(result).length) invalid('请至少填写一项要公开的资料');
  return result;
}

function fromWire(info) {
  if (!object(info)) invalid('未核实公开资料');
  const form = {};
  for (const key of Object.keys(info)) {
    if (!fields.includes(key) || (has(limits,key)?typeof info[key] !== 'string':!Number.isFinite(info[key]))) {
      invalid('未核实公开资料');
    }
    form[key] = String(info[key]);
  }
  const normalized = draft(form);
  if (Object.keys(info).some(k=>normalized[k]!==info[k])) invalid('未核实公开资料');
  return form;
}

function allowed(params) {
  if (!object(params)) return false;
  const {action} = params;
  if (action === 'list') return exact(params,['action']) ||
    (exact(params,['action','after_id']) && id(params.after_id));
  if (!id(params.id)) return false;
  if (action === 'read') return exact(params,['action','id']);
  if (!version(params.expected_version)) return false;
  if (action === 'withdraw') return exact(params,['action','id','expected_version']);
  if (action !== 'submit' || params.consent !== true ||
      !exact(params,['action','id','expected_version','consent','public_info'])) return false;
  try { fromWire(params.public_info); return true; } catch (_) { return false; }
}

module.exports = {draft,fromWire,fields,allowed,id,version};
