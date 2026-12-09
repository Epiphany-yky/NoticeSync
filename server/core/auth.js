#!/usr/bin/env node
/*
 * 认证模块（零依赖）
 * - 手机号+密码注册登录
 * - 密码 scrypt 加盐哈希
 * - HMAC 签名的自实现 token（类似 JWT）
 * 数据：server/data/users.jsonl、server/data/token_secret
 */
'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const DATA_DIR = path.join(__dirname, '..', 'data');
const USERS_FILE = path.join(DATA_DIR, 'users.jsonl');
const SECRET_FILE = path.join(DATA_DIR, 'token_secret');

const PHONE_RE = /^1\d{10,14}$/;

function readJsonl(file) {
  if (!fs.existsSync(file)) return [];
  const arr = [];
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    if (line.trim()) {
      try { arr.push(JSON.parse(line)); } catch (_) {}
    }
  }
  return arr;
}

function writeJsonl(file, arr) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(file, arr.map(x => JSON.stringify(x)).join('\n') + '\n', 'utf8');
}

function getSecret() {
  if (!fs.existsSync(SECRET_FILE)) {
    fs.mkdirSync(DATA_DIR, { recursive: true });
    fs.writeFileSync(SECRET_FILE, crypto.randomBytes(32).toString('hex'), 'utf8');
  }
  return fs.readFileSync(SECRET_FILE, 'utf8').trim();
}

function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const hash = crypto.scryptSync(String(password), salt, 64).toString('hex');
  return `${salt}:${hash}`;
}

function verifyPassword(password, stored) {
  const [salt, hash] = String(stored).split(':');
  if (!salt || !hash) return false;
  const h = crypto.scryptSync(String(password), salt, 64).toString('hex');
  const a = Buffer.from(hash, 'hex');
  const b = Buffer.from(h, 'hex');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

function b64url(obj) {
  return Buffer.from(JSON.stringify(obj)).toString('base64url');
}

function signToken(payload) {
  const header = b64url({ alg: 'HS256', typ: 'JWT' });
  const body = b64url(payload);
  const sig = crypto.createHmac('sha256', getSecret()).update(header + '.' + body).digest('base64url');
  return `${header}.${body}.${sig}`;
}

function verifyToken(token) {
  try {
    const parts = String(token).split('.');
    if (parts.length !== 3) return null;
    const [h, b, sig] = parts;
    const expect = crypto.createHmac('sha256', getSecret()).update(h + '.' + b).digest('base64url');
    if (sig !== expect) return null;
    const payload = JSON.parse(Buffer.from(b, 'base64url').toString('utf8'));
    if (!payload.uid || !payload.exp || payload.exp < Date.now()) return null;
    return payload;
  } catch (_) {
    return null;
  }
}

function makeId() {
  return 'u' + Date.now() + '-' + Math.random().toString(16).slice(2, 6);
}

function register(phone, password) {
  const p = String(phone || '').trim();
  if (!PHONE_RE.test(p)) return { error: '手机号格式不正确' };
  if (!password || String(password).length < 6) return { error: '密码至少 6 位' };
  const users = readJsonl(USERS_FILE);
  if (users.find(u => u.phone === p)) return { error: '该手机号已注册' };
  const user = {
    id: makeId(),
    phone: p,
    password_hash: hashPassword(password),
    created_at: new Date().toISOString()
  };
  users.push(user);
  writeJsonl(USERS_FILE, users);
  return { user: { id: user.id, phone: user.phone } };
}

function login(phone, password) {
  const p = String(phone || '').trim();
  const user = readJsonl(USERS_FILE).find(u => u.phone === p);
  if (!user || !verifyPassword(password, user.password_hash)) return { error: '手机号或密码错误' };
  const token = signToken({ uid: user.id, exp: Date.now() + 7 * 24 * 3600 * 1000 });
  return { token, user: { id: user.id, phone: user.phone } };
}

module.exports = { register, login, verifyToken };
