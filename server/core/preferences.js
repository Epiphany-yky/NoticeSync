'use strict';

/*
 * 收集偏好（关键词）
 * - 用户级：邮箱采集按绑定用户的关键词过滤
 * - 全局：QQ 采集使用 user_id === '__global__' 的关键词
 * 数据：server/data/preferences.jsonl
 */

const fs = require('node:fs');
const path = require('node:path');

const DATA_DIR = path.join(__dirname, '..', 'data');
const PREF_FILE = path.join(DATA_DIR, 'preferences.jsonl');

const GLOBAL_USER = '__global__';

function readJsonl(file) {
  if (!fs.existsSync(file)) return [];
  const rows = [];
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    if (!line.trim()) continue;
    try { rows.push(JSON.parse(line)); } catch (_) {}
  }
  return rows;
}

function writeJsonl(file, rows) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(file, rows.map(r => JSON.stringify(r)).join('\n') + '\n', 'utf8');
}

function normalizeWords(list) {
  return [...new Set((list || []).map(s => String(s).trim()).filter(Boolean))];
}

function getKeywords(userId) {
  const owner = String(userId || '').trim();
  const row = readJsonl(PREF_FILE).find(r => r.user_id === owner);
  if (!row) return { collect: [], filter: [] };
  return { collect: normalizeWords(row.collect), filter: normalizeWords(row.filter) };
}

function setKeywords(userId, collect, filter) {
  const owner = String(userId || '').trim();
  if (!owner) throw new Error('缺少用户标识');
  const record = {
    user_id: owner,
    collect: normalizeWords(collect),
    filter: normalizeWords(filter),
    updated_at: new Date().toISOString()
  };
  const rows = readJsonl(PREF_FILE);
  const idx = rows.findIndex(r => r.user_id === owner);
  if (idx >= 0) rows[idx] = record;
  else rows.push(record);
  writeJsonl(PREF_FILE, rows);
  return { user_id: owner, collect: record.collect, filter: record.filter };
}

function getGlobalKeywords() {
  return getKeywords(GLOBAL_USER);
}

function setGlobalKeywords(collect, filter) {
  return setKeywords(GLOBAL_USER, collect, filter);
}

module.exports = { getKeywords, setKeywords, getGlobalKeywords, setGlobalKeywords };
