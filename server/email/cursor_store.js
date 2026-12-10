'use strict';

/*
 * 邮箱同步游标（用户 + 邮箱维度）
 * 数据：server/data/email_cursors.jsonl
 */

const fs = require('node:fs');
const path = require('node:path');

const DATA_DIR = path.join(__dirname, '..', 'data');
const CURSOR_FILE = path.join(DATA_DIR, 'email_cursors.jsonl');

function normalizeEmail(email) {
  return String(email || '').trim().toLowerCase();
}

function readJsonl(file) {
  if (!fs.existsSync(file)) return [];
  const rows = [];
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    if (!line.trim()) continue;
    try {
      rows.push(JSON.parse(line));
    } catch {
      // 单行损坏不应影响其他游标。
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

function getCursor(userId, email) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const row = readJsonl(CURSOR_FILE).find(item => item.user_id === owner && item.email === mail);
  if (!row) return undefined;
  return { uidValidity: String(row.uid_validity), uid: Number(row.uid) || 0 };
}

function setCursor(userId, email, cursor) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  if (!owner || !mail || !cursor) return null;

  const rows = readJsonl(CURSOR_FILE);
  const index = rows.findIndex(item => item.user_id === owner && item.email === mail);
  const record = {
    user_id: owner,
    email: mail,
    uid_validity: String(cursor.uidValidity || ''),
    uid: Number(cursor.uid) || 0,
    updated_at: new Date().toISOString()
  };
  if (index >= 0) rows[index] = record;
  else rows.push(record);
  writeJsonl(CURSOR_FILE, rows);
  return { uidValidity: record.uid_validity, uid: record.uid };
}

function deleteCursor(userId, email) {
  const owner = String(userId || '').trim();
  const mail = normalizeEmail(email);
  const rows = readJsonl(CURSOR_FILE);
  const next = rows.filter(item => !(item.user_id === owner && item.email === mail));
  if (next.length === rows.length) return false;
  writeJsonl(CURSOR_FILE, next);
  return true;
}

function listCursors() {
  return readJsonl(CURSOR_FILE);
}

module.exports = { getCursor, setCursor, deleteCursor, listCursors };
