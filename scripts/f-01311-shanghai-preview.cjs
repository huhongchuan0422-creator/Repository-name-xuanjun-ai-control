'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const { normalizeUploadKey } = require('./community_mini_key.cjs');

const BASE = 'a3593a0d0bb6121a3ccfccee46f26095055bac7b0e96f6c203ee70fae06bf95a';
const TREE = 'b1c8ce3d8fdfa3237f4001f57aa32d3e599afc5da4ed952dcfa692ab1cc337e0';
const APPID_PIN = 'd8f3512a938702c7b77f75749d485cdd3c548dfb0725adecf955b10747f6d0f2';
const OVERLAY = ['customer-auth.js', 'pages/checkout/index.js', 'pages/home/index.js', 'pages/merchant/index.js', 'session.js', 'showcase-detail-cache.js'];
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const b64 = value => Buffer.from(value, 'base64');
const readJson = name => JSON.parse(fs.readFileSync(name, 'utf8'));
const check = (condition, code) => { if (!condition) throw Error(code); };

function saveJson(name, value, flag = 'wx') {
  fs.writeFileSync(name, JSON.stringify(value) + '\n', { mode: 0o600, flag });
}

function unseal(stage, envelopePath, privateKeyPath) {
  const box = readJson(envelopePath);
  check(box.version === 1, 'F_R4_INVALID_CARRIER_VERSION');
  const key = crypto.privateDecrypt({ key: fs.readFileSync(privateKeyPath), oaepHash: 'sha256' }, b64(box.key));
  const data = b64(box.sealed);
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, b64(box.nonce));
  decipher.setAAD(Buffer.from('F-R4-shanghai-v1-intake'));
  decipher.setAuthTag(data.subarray(-16));
  const raw = Buffer.concat([decipher.update(data.subarray(0, -16)), decipher.final()]);
  const source = JSON.parse(zlib.inflateSync(raw, { maxOutputLength: 1048576 }));
  check(JSON.stringify(Object.keys(source.files).sort()) === JSON.stringify(OVERLAY), 'F_R4_INVALID_OVERLAY_PATHS');
  check(/^wxn_[a-f0-9]{28}$/.test(source.scene), 'F_R4_INVALID_F_STORE_SCENE');
  const receiver = crypto.createPublicKey({ key: b64(source.preview_recipient), format: 'der', type: 'spki' });
  check(receiver.asymmetricKeyType === 'rsa' && receiver.asymmetricKeyDetails.modulusLength === 3072,
    'F_R4_INVALID_PREVIEW_RECIPIENT');
  for (const name of OVERLAY) {
    const output = path.join(stage, 'overlay', name);
    fs.mkdirSync(path.dirname(output), { recursive: true, mode: 0o700 });
    fs.writeFileSync(output, b64(source.files[name]), { flag: 'wx', mode: 0o600 });
  }
  saveJson(path.join(stage, 'preview-params.json'), { scene: source.scene, receiver: source.preview_recipient });
  fs.unlinkSync(privateKeyPath);
}

function verifyProject(projectPath, expected = TREE) {
  function list(dir, base = '') {
    return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
      const name = base + entry.name;
      if (entry.isDirectory()) return list(path.join(dir, entry.name), name + '/');
      check(entry.isFile() && /^[A-Za-z0-9_./-]+$/.test(name), 'F_R4_UNSAFE_PROJECT_TREE');
      return [name];
    });
  }
  const names = list(projectPath).sort();
  check(names.length === 60, 'F_R4_WRONG_SOURCE_COUNT');
  const map = Object.fromEntries(names.map(name => [name, sha(fs.readFileSync(path.join(projectPath, name)))]));
  check(sha(JSON.stringify(map)) === expected, 'F_R4_TARGET_TREE_MISMATCH');
}

function deliverPreview(params, image) {
  const key = crypto.randomBytes(32);
  const nonce = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, nonce);
  cipher.setAAD(Buffer.from('F-R4-shanghai-v1-preview'));
  const data = Buffer.concat([cipher.update(image), cipher.final(), cipher.getAuthTag()]);
  const recipient = crypto.createPublicKey({ key: b64(params.receiver), format: 'der', type: 'spki' });
  const envelope = JSON.stringify({ version: 1,
    key: crypto.publicEncrypt({ key: recipient, oaepHash: 'sha256' }, key).toString('base64'),
    nonce: nonce.toString('base64'), sealed: data.toString('base64') });
  const chunks = Buffer.from(envelope).toString('base64').match(/.{1,1800}/g);
  for (const [index, chunk] of chunks.entries()) console.log(`F_R4_PREVIEW_PAYLOAD ${index + 1}/${chunks.length} ${chunk}`);
}

function releasePreview(stage, imagePath, previewProof, params) {
  const image = fs.readFileSync(imagePath);
  const png = image.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex'));
  const jpeg = image.subarray(0, 3).equals(Buffer.from('ffd8ff', 'hex'));
  check(image.length >= 64 && image.length <= 1048576 && (png || jpeg), 'F_R4_WECHAT_PREVIEW_IMAGE_INVALID');
  check(!fs.existsSync(previewProof), 'F_R4_PREVIEW_ALREADY_PRESENT');
  deliverPreview(params, image);
  saveJson(previewProof, { tree: TREE, image_sha256: sha(image), run: process.env.GITHUB_RUN_ID });
  fs.unlinkSync(imagePath);
  fs.unlinkSync(path.join(stage, 'preview-params.json'));
  console.log(`F_R4_WECHAT_PREVIEW_CREATED ${sha(image)}`);
}

function stageProject(stage, original) {
  const base = path.join(original, 'project');
  const candidate = path.join(stage, 'project');
  verifyProject(base, BASE);
  fs.cpSync(base, candidate, { recursive: true, errorOnExist: true, force: false });
  for (const name of OVERLAY) {
    fs.copyFileSync(path.join(stage, 'overlay', name), path.join(candidate, name));
  }
  verifyProject(candidate);
  console.log('F_01311_TARGET_TREE_VERIFIED ' + TREE);
}

async function preview(stage) {
  const projectPath = path.join(stage, 'project');
  const previewProof = path.join(stage, 'preview-proof.json');
  const imagePath = path.join(stage, 'preview.jpg');
  const appid = process.env.WECHAT_MINIPROGRAM_APPID || '';
  check(/^wx[0-9a-f]{16}$/.test(appid) && sha(appid) === APPID_PIN
    && readJson(path.join(projectPath, 'project.config.json')).appid === appid, 'F_R4_WRONG_APPID');
  verifyProject(projectPath);
  const ciRoot = path.join(stage, 'sdk', 'node_modules', 'miniprogram-ci');
  check(readJson(path.join(ciRoot, 'package.json')).version === '2.1.31', 'F_R4_WRONG_OFFICIAL_CI');
  const privateKey = normalizeUploadKey(process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY);
  delete process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY;
  const params = readJson(path.join(stage, 'preview-params.json'));
  check(!fs.existsSync(imagePath) && !fs.existsSync(previewProof), 'F_R4_PREVIEW_ALREADY_PRESENT');
  const restore = [console.log, console.error, console.warn, process.stdout.write, process.stderr.write];
  try {
    console.log = console.error = console.warn = () => {};
    process.stdout.write = process.stderr.write = () => true;
    const ci = require(ciRoot);
    const project = new ci.Project({ appid, type: 'miniProgram', projectPath, privateKey,
      ignores: ['**/*.test.cjs', 'node_modules/**/*'] });
    const setting = { es6: true, es7: true, minify: true };
    const execution = { project, setting, robot: 1, threads: 1, onProgressUpdate: () => {} };
    const compiled = await ci.getCompiledResult(execution);
    check(compiled && Object.keys(compiled).some(name => name.endsWith('app.js')), 'F_R4_OFFICIAL_COMPILE_FAILED');
    check(!Object.keys(compiled).filter(name => name.endsWith('.js'))
      .some(name => /require\s*\([^)]*\.json/.test(String(compiled[name]))), 'F_R4_RUNTIME_JSON_REQUIRE');
    await ci.preview({ ...execution, desc: 'F 0.13.11 login, workbench and amount preview', pagePath: 'pages/checkout/index',
      searchQuery: 'scene=' + encodeURIComponent(params.scene) + '&f_checkout=1', qrcodeFormat: 'image', qrcodeOutputDest: imagePath });
  } finally {
    [console.log, console.error, console.warn, process.stdout.write, process.stderr.write] = restore;
  }
  releasePreview(stage, imagePath, previewProof, params);
}

async function main() {
  const [operation, stage, value, key] = process.argv.slice(2);
  if (operation === 'unseal') unseal(stage, value, key);
  else if (operation === 'prepare') stageProject(stage, value);
  else if (operation === 'preview') await preview(stage);
  else throw Error('F_R4_INVALID_OPERATION');
}

main().catch(error => {
  const status = /^F_R4_[A-Z0-9_]+$/.test(error?.message) ? error.message : 'F_R4_CI_STAGE_FAILED';
  const number = Number.isInteger(error?.errCode) ? ` error_code=${error.errCode}` : '';
  console.error(status + number);
  process.exitCode = 1;
});
