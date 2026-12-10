#!/usr/bin/env node
/*
 * 通知仓库（Repository）——数据访问层
 * 现阶段用 JSONL 文件存储：data/notices.jsonl
 * 未来切换 MySQL 时，只需替换本模块实现，上层（pipeline/server）不变。
 */
'use strict';

const fs = require('fs');
const path = require('path');

const DATA_DIR = path.join(__dirname, '..', 'data');
const STORE_FILE = path.join(DATA_DIR, 'notices.jsonl');

function readAll() {
  if (!fs.existsSync(STORE_FILE)) return [];
  const arr = [];
  for (const line of fs.readFileSync(STORE_FILE, 'utf8').split(/\r?\n/)) {
    if (line.trim()) {
      try { arr.push(JSON.parse(line)); } catch (_) {}
    }
  }
  return arr;
}

function writeAll(arr) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(STORE_FILE, arr.map(n => JSON.stringify(n)).join('\n') + '\n', 'utf8');
}

function makeId() {
  return 'n' + Date.now() + '-' + Math.random().toString(16).slice(2, 6);
}

function makeDedupKey(record) {
  const title = String(record.title || '').replace(/[\s\p{P}\p{S}]/gu, '').toLowerCase();
  const m = String(record.time_text || '').match(/(\d{1,2})月(\d{1,2})[日号]/);
  const date = m ? `${Number(m[1])}-${Number(m[2])}` : '';
  if (!title || !date) return null;
  return title + '|' + date;
}

function findDuplicate(record) {
  const key = makeDedupKey(record);
  if (!key) return null;
  return readAll().find(n => makeDedupKey(n) === key) || null;
}

function list(query) {
  let arr = readAll();
  query = query || {};
  if (query.status) arr = arr.filter(n => n.status === query.status);
  if (query.category) arr = arr.filter(n => n.category === query.category);
  if (query.keyword) {
    const kw = query.keyword;
    arr = arr.filter(n => (n.title + ' ' + n.content + ' ' + n.location).includes(kw));
  }
  arr.sort((a, b) => (b.created_at || '').localeCompare(a.created_at || ''));
  return arr;
}

function findById(id) {
  return readAll().find(n => n.id === id) || null;
}

function insert(record) {
  const arr = readAll();
  const now = new Date().toISOString();
  const item = {
    id: record.id || makeId(),
    category: record.category || '其他',
    title: record.title || '',
    publisher: record.publisher || '',
    content: record.content || '',
    time_text: record.time_text || '',
    start_time: record.start_time || '',
    end_time: record.end_time || '',
    location: record.location || '',
    source: record.source || 'unknown',
    confidence: record.confidence || 'medium',
    status: record.status || 'pending',
    user_id: record.user_id,
    group_id: record.group_id,
    created_at: record.created_at || now,
    updated_at: record.updated_at || now
  };
  arr.push(item);
  writeAll(arr);
  return item;
}

function update(id, patch) {
  const arr = readAll();
  const idx = arr.findIndex(n => n.id === id);
  if (idx === -1) return null;
  const allow = ['category', 'title', 'publisher', 'content', 'time_text', 'start_time', 'end_time', 'location', 'source', 'confidence', 'status'];
  for (const k of allow) {
    if (patch[k] !== undefined) arr[idx][k] = patch[k];
  }
  arr[idx].updated_at = new Date().toISOString();
  writeAll(arr);
  return arr[idx];
}

function remove(id) {
  const arr = readAll();
  const idx = arr.findIndex(n => n.id === id);
  if (idx === -1) return false;
  arr.splice(idx, 1);
  writeAll(arr);
  return true;
}

module.exports = { list, findById, insert, update, remove, findDuplicate, makeDedupKey };
