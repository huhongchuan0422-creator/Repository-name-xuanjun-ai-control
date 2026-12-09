'use strict';

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const { normalizeUploadKey } = require('./community_mini_key.cjs');

const TREE = 'c5a4f648b38d6c6e12fbafbf9b955bdc9370d0c4d7b4ab4a84e29d73d354b25d';
const APPID_PIN = 'd8f3512a938702c7b77f75749d485cdd3c548dfb0725adecf955b10747f6d0f2';
const OVERLAY = ['pages/checkout/index.js', 'pages/checkout/index.wxml', 'payment.js', 'session.js'].sort();
const VERSION = '0.13.9';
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

function verifyProject(projectPath) {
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
  check(sha(JSON.stringify(map)) === TREE, 'F_R4_TARGET_TREE_MISMATCH');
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

async function run(operation, stage, gate) {
  check(['preview', 'upload'].includes(operation), 'F_R4_INVALID_OPERATION');
  const projectPath = path.join(stage, 'project');
  const previewProof = path.join(stage, 'preview-proof.json');
  const imagePath = path.join(stage, 'preview.png');
  const appid = process.env.WECHAT_MINIPROGRAM_APPID || '';
  check(/^wx[0-9a-f]{16}$/.test(appid) && sha(appid) === APPID_PIN
    && readJson(path.join(projectPath, 'project.config.json')).appid === appid, 'F_R4_WRONG_APPID');
  verifyProject(projectPath);
  const ciRoot = path.join(stage, 'sdk', 'node_modules', 'miniprogram-ci');
  check(readJson(path.join(ciRoot, 'package.json')).version === '2.1.31', 'F_R4_WRONG_OFFICIAL_CI');
  check(process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY, 'F_R4_UPLOAD_KEY_REFERENCE_MISSING');
  const privateKey = normalizeUploadKey(process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY);
  delete process.env.WECHAT_MINIPROGRAM_PRIVATE_KEY;
  const params = operation === 'preview' ? readJson(path.join(stage, 'preview-params.json')) : null;
  let proof;
  if (operation === 'upload') {
    proof = readJson(previewProof);
    check(proof.tree === TREE && proof.image_sha256 === gate, 'F_R4_CONFIRMED_PREVIEW_REQUIRED');
  } else {
    check(!fs.existsSync(imagePath) && !fs.existsSync(previewProof), 'F_R4_PREVIEW_ALREADY_PRESENT');
  }

  const restore = [console.log, console.error, console.warn, process.stdout.write, process.stderr.write];
  let result, marker;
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
    if (operation === 'preview') {
      result = await ci.preview({ ...execution, desc: 'F R4 same-store preview', pagePath: 'pages/checkout/index',
        searchQuery: 'scene=' + encodeURIComponent(params.scene), qrcodeFormat: 'image', qrcodeOutputDest: imagePath });
    } else {
      const fence = path.join(path.dirname(stage), 'f-r4-c5a4f648-development-upload-attempted');
      try { fs.mkdirSync(fence, { mode: 0o700 }); }
      catch (cause) { throw Error(cause.code === 'EEXIST' ? 'F_R4_UPLOAD_ALREADY_ATTEMPTED' : 'F_R4_UPLOAD_FENCE_UNAVAILABLE'); }
      marker = path.join(fence, 'receipt.json');
      saveJson(marker, { status: 'UPLOAD_STARTED_OUTCOME_UNKNOWN_DO_NOT_RETRY', tree: TREE, version: VERSION,
        run: process.env.GITHUB_RUN_ID });
      result = await ci.upload({ ...execution, version: VERSION, desc: 'F R4 development only' });
      check(result && (!Number.isInteger(result.errCode) || result.errCode === 0), 'F_R4_PROVIDER_UPLOAD_FAILED');
      saveJson(marker, { status: 'DEVELOPMENT_VERSION_UPLOADED', tree: TREE, version: VERSION,
        run: process.env.GITHUB_RUN_ID }, 'w');
    }
  } finally {
    [console.log, console.error, console.warn, process.stdout.write, process.stderr.write] = restore;
  }
  if (operation === 'preview') {
    releasePreview(stage, imagePath, previewProof, params);
  } else {
    console.log(`F_R4_DEVELOPMENT_VERSION_UPLOADED ${VERSION} ${TREE}`);
  }
}

async function main() {
  const [operation, stage, value, key] = process.argv.slice(2);
  if (operation === 'unseal') unseal(stage, value, key);
  else if (operation === 'recover-preview') {
    verifyProject(path.join(stage, 'project'));
    releasePreview(stage, path.join(stage, 'preview.png'), path.join(stage, 'preview-proof.json'),
      readJson(path.join(stage, 'preview-params.json')));
  }
  else await run(operation, stage, value);
}

main().catch(error => {
  const status = /^F_R4_[A-Z0-9_]+$/.test(error?.message) ? error.message : 'F_R4_CI_STAGE_FAILED';
  const number = Number.isInteger(error?.errCode) ? ` error_code=${error.errCode}` : '';
  console.error(status + number);
  process.exitCode = 1;
});
