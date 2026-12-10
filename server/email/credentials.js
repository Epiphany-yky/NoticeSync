'use strict';

/*
 * 邮箱凭证存储（邮箱模块内部）
 * - 授权码使用 AES-256-GCM 加密后写入 server/data/email_credentials.jsonl
 * - 密钥优先取 EMAIL_CRED_KEY（32 字节 hex/base64），否则使用 server/data/email_key（0600）
 * - 对外只返回脱敏邮箱，任何日志和错误都不包含授权码
 */

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const DATA_DIR = path.join(__dirname, '..', 'data');
const CRED_FILE = path.join(DATA_DIR, 'email_credentials.jsonl');
const KEY_FILE = path.join(DATA_DIR, 'email_key');

class MailCredentialError extends Error {}

function normalizeEmail(email) {
  return String(email || '').trim().toLowerCase();
}

function maskEmail(email) {
  const text = normalizeEmail(email);
  const at = text.indexOf('@');
  if (at <= 0) return '***';
  return text.slice(0, 1) + '***' + text.slice(at);
}

function readJsonl(file) {
  if (!fs.existsSync(file)) return [];
  const rows = [];
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    if (!line.trim()) continue;
    try {
      rows.push(JSON.parse(line));
    } catch {
      // 单行损坏不应阻断其他绑定。
    }
  }
  return rows;
}

function writeJsonl(file, rows) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  const text = rows.map(row => JSON.stringify(row)).join('\n') + '\n';
  const tmp = file + '.' + process.pid + '.tmp';
  fs.writeFileSync(tmp, text, { encoding: 'utf8', mode: 0o600 });
  try {
    fs.renameSync(tmp, file);
  } catch {
    // Windows 不允许 rename 覆盖已存在文件，退回直接写入。
    fs.writeFileSync(file, text, { encoding: 'utf8', mode: 0o600 });
    try {
      fs.rmSync(tmp, { force: true });
    } catch {
      // 临时文件清理失败不影响主流程。
    }
  }
}

function parseKey(text) {
  const raw = String(text || '').trim();
  if (!raw) return null;
  const buf = /^[0-9a-fA-F]{64}$/.test(raw)
    ? Buffer.from(raw, 'hex')
    : Buffer.from(raw, 'base64');
  return buf.length === 32 ? buf : null;
}

function loadKey() {
  const fromEnv = parseKey(process.env.EMAIL_CRED_KEY);
  if (fromEnv) return fromEnv;
  if (process.env.EMAIL_CRED_KEY) {
    throw new MailCredentialError('EMAIL_CRED_KEY 必须是 32 字节的 hex 或 base64。');
  }

  if (fs.existsSync(KEY_FILE)) {
    const fromFile = parseKey(fs.readFileSync(KEY_FILE, 'utf8'));
    if (!fromFile) throw new MailCredentialError('邮箱密钥文件格式不正确。');
    return fromFile;
  }

  fs.mkdirSync(DATA_DIR, { recursive: true });
  const generated = crypto.randomBytes(32);
  fs.writeFileSync(KEY_FILE, generated.toString('hex'), { encoding: 'utf8', mode: 0o600 });
  console.warn('[邮箱凭证] 已生成本地密钥 server/data/email_key，请勿提交仓库；生产环境建议使用 EMAIL_CRED_KEY。');
  return generated;
}

function aadOf(userId, email) {
  return Buffer.from(String(userId) + '|' + String(email), 'utf8');
}

function encryptAuthCode(authCode, userId, email) {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', loadKey(), iv);
  cipher.setAAD(aadOf(userId, email));
  const ciphertext = Buffer.concat([cipher.update(String(authCode), 'utf8'), cipher.final()]);
  return {
    iv: iv.toString('base64'),
    tag: cipher.getAuthTag().toString('base64'),
    ciphertext: ciphertext.toString('base64')
  };
}

function decryptAuthCode(record) {
  const decipher = crypto.createDecipheriv(
    'aes-256-gcm',
    loadKey(),
    Buffer.from(record.iv, 'base64')
  );
  decipher.setAAD(aadOf(record.user_id, record.email));
  decipher.setAuthTag(Buffer.from(record.tag, 'base64'));
  return Buffer.concat([
    decipher.update(Buffer.from(record.ciphertext, 'base64')),
    decipher.final()
  ]).toString('utf8');
}

function listCredentials() {
  return readJsonl(CRED_FILE).map(row => ({
    user_id: row.user_id,
    email: row.email,
    created_at: row.created_at,
    updated_at: row.updated_at
  }));
}

function saveCredential(userId, email, authCode) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const code = String(authCode || '').trim();
  if (!owner) throw new MailCredentialError('缺少用户标识。');
  if (!mail || !code) throw new MailCredentialError('请输入完整的 QQ 邮箱地址和授权码。');

  const rows = readJsonl(CRED_FILE);
  const conflict = rows.find(row => row.email === mail && row.user_id !== owner);
  if (conflict) throw new MailCredentialError('该邮箱已被其他用户绑定。');

  const sealed = encryptAuthCode(code, owner, mail);
  const now = new Date().toISOString();
  const index = rows.findIndex(row => row.user_id === owner && row.email === mail);
  const record = {
    v: 1,
    user_id: owner,
    email: mail,
    ...sealed,
    created_at: index >= 0 ? rows[index].created_at : now,
    updated_at: now
  };
  if (index >= 0) rows[index] = record;
  else rows.push(record);
  writeJsonl(CRED_FILE, rows);
  return { user_id: owner, email: mail, created_at: record.created_at, updated_at: now };
}

function getCredential(userId, email) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const record = readJsonl(CRED_FILE).find(row => row.user_id === owner && row.email === mail);
  if (!record) return null;
  try {
    return { user: record.email, pass: decryptAuthCode(record) };
  } catch {
    throw new MailCredentialError('邮箱凭证无法解密，请重新绑定。');
  }
}

function deleteCredential(userId, email) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const rows = readJsonl(CRED_FILE);
  const next = rows.filter(row => !(row.user_id === owner && row.email === mail));
  if (next.length === rows.length) return false;
  writeJsonl(CRED_FILE, next);
  return true;
}

function mapScanError(error) {
  if (error instanceof MailCredentialError) return error;
  if (error && error.authenticationFailed) {
    return new MailCredentialError('授权码无效，请检查 IMAP 服务是否开启。');
  }
  if (error && ['ENOTFOUND', 'ETIMEDOUT', 'ECONNREFUSED', 'ECONNRESET'].includes(error.code)) {
    return new MailCredentialError('无法连接 QQ 邮箱，请检查网络后重试。');
  }
  return new MailCredentialError('邮箱绑定失败，请检查邮箱地址、授权码和 IMAP 服务状态。');
}

async function bindMailbox(userId, email, authCode, options) {
  const opts = options || {};
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const code = String(authCode || '').trim();
  if (!owner) throw new MailCredentialError('缺少用户标识。');
  if (!mail || !code) throw new MailCredentialError('请输入完整的 QQ 邮箱地址和授权码。');

  const scanInbox = opts.scanInbox || ((auth) => require('./qq_mail').scanInbox(auth, { limit: 1 }));
  try {
    await scanInbox({ user: mail, pass: code });
  } catch (error) {
    throw mapScanError(error);
  }

  saveCredential(owner, mail, code);
  return { email: maskEmail(mail), bound: true };
}

function unbindMailbox(userId, email) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const removed = deleteCredential(owner, mail);
  try {
    require('./cursor_store').deleteCursor(owner, mail);
  } catch {
    // 游标不存在或游标模块不可用时，绑定仍然应被删除。
  }
  return removed;
}

module.exports = {
  MailCredentialError,
  bindMailbox,
  unbindMailbox,
  saveCredential,
  getCredential,
  listCredentials,
  deleteCredential,
  maskEmail,
  normalizeEmail
};
