'use strict';

/*
 * 日历订阅模块
 * - 为每个用户签发长期 token，ICS 地址不需要登录（token 即凭证）
 * - buildIcs：把已发布通知渲染为 RFC 5545 文本
 * 数据：server/data/calendar_tokens.jsonl
 */

const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const DATA_DIR = path.join(__dirname, '..', 'data');
const TOKEN_FILE = path.join(DATA_DIR, 'calendar_tokens.jsonl');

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

// 一个用户只保留一个长期 token，重复申请返回同一个
function issueToken(userId) {
  const owner = String(userId || '').trim();
  if (!owner) return '';
  const rows = readJsonl(TOKEN_FILE);
  const existing = rows.find(r => r.user_id === owner);
  if (existing) return existing.token;
  const token = crypto.randomBytes(24).toString('hex');
  rows.push({ user_id: owner, token, created_at: new Date().toISOString() });
  writeJsonl(TOKEN_FILE, rows);
  return token;
}

function getUserIdByToken(token) {
  const value = String(token || '').trim();
  if (!value) return null;
  const row = readJsonl(TOKEN_FILE).find(r => r.token === value);
  return row ? row.user_id : null;
}

// 解析 AI 产出的本地时间 ISO（如 2026-11-15T14:00:00），返回 Date（本地时区）
function parseLocalIso(iso) {
  const m = String(iso || '').match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?/);
  if (!m) return null;
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]) || 0);
}

function pad2(n) {
  return String(n).padStart(2, '0');
}

function formatLocal(date) {
  return `${date.getFullYear()}${pad2(date.getMonth() + 1)}${pad2(date.getDate())}` +
    `T${pad2(date.getHours())}${pad2(date.getMinutes())}${pad2(date.getSeconds())}`;
}

function formatUtc(date) {
  const u = new Date(date.getTime() + date.getTimezoneOffset() * 60000);
  return `${u.getFullYear()}${pad2(u.getMonth() + 1)}${pad2(u.getDate())}` +
    `T${pad2(u.getHours())}${pad2(u.getMinutes())}${pad2(u.getSeconds())}Z`;
}

function escapeIcs(value) {
  return String(value)
    .replace(/\\/g, '\\\\')
    .replace(/;/g, '\\;')
    .replace(/,/g, '\\,')
    .replace(/\r\n/g, '\\n')
    .replace(/\n/g, '\\n')
    .replace(/\r/g, '\\n');
}

// 按 RFC 5545 折行：每行不超过 75 字节（UTF-8），续行以空格开头
function foldLine(line) {
  const max = 75;
  const out = [];
  let chunk = '';
  let bytes = 0;
  for (const ch of line) {
    const size = Buffer.byteLength(ch, 'utf8');
    const limit = out.length === 0 ? max : max - 1;
    if (bytes + size > limit) {
      out.push(chunk);
      chunk = '';
      bytes = 0;
    }
    chunk += ch;
    bytes += size;
  }
  out.push(chunk);
  return out.join('\r\n ');
}

function buildIcs(notices) {
  const lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//NoticeSync//校园通知//CN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:' + escapeIcs('校园通知 · 通知同步'),
    'X-WR-TIMEZONE:Asia/Shanghai'
  ];

  for (const n of notices || []) {
    const start = parseLocalIso(n.start_time);
    if (!start) continue;
    let end = parseLocalIso(n.end_time);
    if (!end || end.getTime() <= start.getTime()) {
      end = new Date(start.getTime() + 60 * 60 * 1000);
    }

    lines.push('BEGIN:VEVENT');
    lines.push('UID:' + (n.id || crypto.randomUUID()) + '@noticesync');
    lines.push('DTSTAMP:' + formatUtc(new Date()));
    lines.push('DTSTART:' + formatLocal(start));
    lines.push('DTEND:' + formatLocal(end));
    lines.push('SUMMARY:' + escapeIcs(n.title || '校园通知'));
    if (n.location && n.location.trim()) {
      lines.push('LOCATION:' + escapeIcs(n.location.trim()));
    }
    const desc = [
      n.time_text ? '时间：' + n.time_text : '',
      n.publisher ? '发布人：' + n.publisher : '',
      n.category ? '分类：' + n.category : '',
      n.content ? '\n' + n.content : ''
    ].filter(Boolean).join('\n');
    lines.push('DESCRIPTION:' + escapeIcs(desc));
    if (n.category && n.category.trim()) {
      lines.push('CATEGORIES:' + escapeIcs(n.category.trim()));
    }
    lines.push('STATUS:CONFIRMED');
    lines.push('END:VEVENT');
  }

  lines.push('END:VCALENDAR');
  return lines.map(foldLine).join('\r\n') + '\r\n';
}

module.exports = { issueToken, getUserIdByToken, buildIcs };
