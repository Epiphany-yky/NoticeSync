#!/usr/bin/env node
/*
 * 群绑定模块（零依赖）
 * - 群列表：qqbot 收到 GROUP_ADD_ROBOT 事件时记录
 * - 绑定码：用户申请 6 位码，群里 @机器人 绑定码 后完成绑定
 * 数据：server/data/groups.jsonl、user_groups.jsonl、pending_binds.jsonl
 */
'use strict';

const fs = require('fs');
const path = require('path');

const DATA_DIR = path.join(__dirname, '..', 'data');
const GROUPS_FILE = path.join(DATA_DIR, 'groups.jsonl');
const USER_GROUPS_FILE = path.join(DATA_DIR, 'user_groups.jsonl');
const PENDING_FILE = path.join(DATA_DIR, 'pending_binds.jsonl');

const BIND_EXPIRE_MS = 10 * 60 * 1000; // 10 分钟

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

function makeCode() {
  return String(Math.floor(100000 + Math.random() * 900000));
}

function ensureGroup(groupId, name) {
  const groups = readJsonl(GROUPS_FILE);
  let g = groups.find(x => x.group_id === groupId);
  if (!g) {
    g = { group_id: groupId, name: name || '', enabled: true, created_at: new Date().toISOString() };
    groups.push(g);
    writeJsonl(GROUPS_FILE, groups);
  } else if (name && !g.name) {
    // 拿到真群名后补上（不覆盖用户手动备注的名字）
    g.name = String(name).trim();
    writeJsonl(GROUPS_FILE, groups);
  }
  return g;
}

function renameGroup(groupId, name) {
  const groups = readJsonl(GROUPS_FILE);
  const g = groups.find(x => x.group_id === groupId);
  if (!g) return null;
  g.name = String(name || '').trim();
  writeJsonl(GROUPS_FILE, groups);
  return { group_id: g.group_id, name: g.name, enabled: g.enabled !== false };
}

function listGroups() {
  return readJsonl(GROUPS_FILE).map(g => ({
    group_id: g.group_id,
    name: g.name || '',
    enabled: g.enabled !== false,
    created_at: g.created_at
  }));
}

function setGroupEnabled(groupId, enabled) {
  const groups = readJsonl(GROUPS_FILE);
  const g = groups.find(x => x.group_id === groupId);
  if (!g) return null;
  g.enabled = !!enabled;
  writeJsonl(GROUPS_FILE, groups);
  return { group_id: g.group_id, name: g.name || '', enabled: g.enabled };
}

function getGroupEnabled(groupId) {
  const g = readJsonl(GROUPS_FILE).find(x => x.group_id === groupId);
  // 未登记的群默认开启（首次消息会自动登记）
  return g ? g.enabled !== false : true;
}

// 删除机器人已加入的群：同时清掉该群的绑定关系与待消费绑定码
function removeGroup(groupId) {
  const groups = readJsonl(GROUPS_FILE);
  const next = groups.filter(x => x.group_id !== groupId);
  if (next.length === groups.length) return false;
  writeJsonl(GROUPS_FILE, next);

  const ug = readJsonl(USER_GROUPS_FILE).filter(x => x.group_id !== groupId);
  writeJsonl(USER_GROUPS_FILE, ug);

  const pending = readJsonl(PENDING_FILE).filter(x => x.group_id !== groupId);
  writeJsonl(PENDING_FILE, pending);
  return true;
}

// 解绑当前用户与某个群
function unbindGroup(userId, groupId) {
  const rows = readJsonl(USER_GROUPS_FILE);
  const next = rows.filter(x => !(x.user_id === userId && x.group_id === groupId));
  if (next.length === rows.length) return false;
  writeJsonl(USER_GROUPS_FILE, next);
  return true;
}

function createBindCode(userId, groupId) {
  const gid = groupId ? String(groupId) : '';
  // 新流程允许「先拿码、后拉群」：group_id 为空时不绑定具体群
  if (gid) ensureGroup(gid, '');
  const pending = readJsonl(PENDING_FILE);
  // 清理过期码
  const now = Date.now();
  const fresh = pending.filter(p => p.expires_at > now);
  const code = makeCode();
  const item = {
    code,
    user_id: userId,
    group_id: gid,
    expires_at: now + BIND_EXPIRE_MS
  };
  fresh.push(item);
  writeJsonl(PENDING_FILE, fresh);
  return { code, expires_at: item.expires_at };
}

function consumeBindCode(groupId, code) {
  const pending = readJsonl(PENDING_FILE);
  const now = Date.now();
  // 群绑定码只允许在指定群消费；无群绑定码可在任意群消费（消费时落定该群）
  const idx = pending.findIndex(p =>
    p.code === code && p.expires_at > now && (!p.group_id || p.group_id === groupId)
  );
  if (idx === -1) return null;
  const item = pending[idx];
  pending.splice(idx, 1);
  writeJsonl(PENDING_FILE, pending);

  ensureGroup(groupId, '');
  const ug = readJsonl(USER_GROUPS_FILE);
  if (!ug.find(x => x.user_id === item.user_id && x.group_id === groupId)) {
    ug.push({ user_id: item.user_id, group_id: groupId, created_at: new Date().toISOString() });
    writeJsonl(USER_GROUPS_FILE, ug);
  }
  return item.user_id;
}

function listUserGroups(userId) {
  const groups = readJsonl(GROUPS_FILE);
  return readJsonl(USER_GROUPS_FILE)
    .filter(x => x.user_id === userId)
    .map(x => {
      const g = groups.find(y => y.group_id === x.group_id);
      return {
        group_id: x.group_id,
        name: g ? g.name : '',
        bound_at: x.created_at
      };
    });
}

module.exports = { ensureGroup, listGroups, setGroupEnabled, getGroupEnabled, renameGroup, removeGroup, unbindGroup, createBindCode, consumeBindCode, listUserGroups };
