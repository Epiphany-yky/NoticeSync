#!/usr/bin/env node
/*
 * 通知数据服务 server.js（第一版）
 * 提供接口：/api/parse、/api/notices、/api/pending
 * 存储：data/notices.jsonl（每行一条通知 JSON）
 * 用法：node server.js [端口，默认 3001]
 */
'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');
const { parseNotice, isNonNotice } = require('./parser');
const { parseWithAI } = require('./aiParser');

const PORT = Number(process.argv[2] || process.env.PORT || 3001);
const DATA_DIR = path.join(__dirname, 'data');
const STORE_FILE = path.join(DATA_DIR, 'notices.jsonl');

let notices = loadStore();

function loadStore() {
  if (!fs.existsSync(STORE_FILE)) return [];
  const arr = [];
  for (const line of fs.readFileSync(STORE_FILE, 'utf8').split(/\r?\n/)) {
    if (line.trim()) {
      try { arr.push(JSON.parse(line)); } catch (_) {}
    }
  }
  return arr;
}

function saveStore() {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.writeFileSync(STORE_FILE, notices.map(n => JSON.stringify(n)).join('\n') + '\n', 'utf8');
}

function sendJson(res, code, obj) {
  res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(obj, null, 2));
}

function readBody(req) {
  return new Promise((resolve) => {
    const chunks = [];
    req.on('data', c => chunks.push(c));
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
  });
}

function makeId() {
  return 'n' + Date.now() + '-' + Math.random().toString(16).slice(2, 6);
}

function nowIso() {
  return new Date().toISOString();
}

function needAI(parsed) {
  const badTitle = /^(@全体成员|腾讯文档|\[群聊的聊天记录\]|统一回复)/;
  return parsed.confidence !== 'high'
    || parsed.category === '其他'
    || !parsed.title
    || badTitle.test(parsed.title);
}

async function doParse(text) {
  const rule = parseNotice(text, {});
  let parsed = { ...rule, non_notice: false };
  if (isNonNotice(text)) {
    parsed = { category: '其他', title: '', publisher: '', content: text, time_text: '', start_time: '', end_time: '', location: '', confidence: 'low', non_notice: true };
  } else if (needAI(parsed)) {
    try {
      const ai = await parseWithAI(text);
      parsed = {
        ...parsed,
        category: ai.category !== '其他' ? ai.category : parsed.category,
        title: ai.title || parsed.title,
        time_text: ai.time_text || parsed.time || '',
        start_time: ai.start_time || '',
        end_time: ai.end_time || '',
        location: ai.location || parsed.location,
        confidence: ai.confidence || parsed.confidence,
        non_notice: false
      };
    } catch (_) {
      parsed.time_text = parsed.time_text || parsed.time || '';
    }
  } else {
    parsed.time_text = parsed.time || '';
  }
  delete parsed.time;
  return parsed;
}

function listNotices(query) {
  let arr = notices.slice();
  if (query.status) arr = arr.filter(n => n.status === query.status);
  if (query.category) arr = arr.filter(n => n.category === query.category);
  if (query.keyword) {
    const kw = query.keyword;
    arr = arr.filter(n => (n.title + ' ' + n.content + ' ' + n.location).includes(kw));
  }
  arr.sort((a, b) => (b.created_at || '').localeCompare(a.created_at || ''));
  return arr;
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const pathname = url.pathname;
  const method = req.method;

  if (pathname === '/api/parse' && method === 'POST') {
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    const text = String(body.text || '');
    if (!text.trim()) return sendJson(res, 400, { error: 'text 不能为空' });
    const parsed = await doParse(text);
    return sendJson(res, 200, { parsed });
  }

  if (pathname === '/api/notices' && method === 'GET') {
    return sendJson(res, 200, { notices: listNotices(url.searchParams) });
  }

  if (pathname === '/api/notices' && method === 'POST') {
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    if (!body.title || !body.content) {
      return sendJson(res, 400, { error: 'title 和 content 不能为空' });
    }
    const record = {
      id: makeId(),
      category: body.category || '其他',
      title: body.title,
      publisher: body.publisher || '',
      content: body.content,
      time_text: body.time_text || '',
      start_time: body.start_time || '',
      end_time: body.end_time || '',
      location: body.location || '',
      source: body.source || 'upload',
      confidence: body.confidence || (body.status === 'published' ? 'high' : 'medium'),
      status: body.status || 'pending',
      created_at: nowIso(),
      updated_at: nowIso()
    };
    notices.push(record);
    saveStore();
    return sendJson(res, 201, record);
  }

  if (pathname === '/api/pending' && method === 'GET') {
    return sendJson(res, 200, { notices: listNotices({ status: 'pending' }) });
  }

  const mItem = pathname.match(/^\/api\/notices\/([^/]+)$/);
  if (mItem) {
    const id = decodeURIComponent(mItem[1]);
    const idx = notices.findIndex(n => n.id === id);
    if (idx === -1) return sendJson(res, 404, { error: '通知不存在' });

    if (method === 'GET') {
      return sendJson(res, 200, notices[idx]);
    }
    if (method === 'PUT') {
      let body = {};
      try { body = JSON.parse(await readBody(req)); } catch (_) {}
      const allow = ['category', 'title', 'publisher', 'content', 'time_text', 'start_time', 'end_time', 'location', 'source', 'confidence', 'status'];
      for (const k of allow) {
        if (body[k] !== undefined) notices[idx][k] = body[k];
      }
      notices[idx].updated_at = nowIso();
      saveStore();
      return sendJson(res, 200, notices[idx]);
    }
    if (method === 'DELETE') {
      notices.splice(idx, 1);
      saveStore();
      return sendJson(res, 204, {});
    }
    return sendJson(res, 405, { error: 'Method Not Allowed' });
  }

  return sendJson(res, 404, { error: 'Not Found' });
});

server.listen(PORT, '127.0.0.1', () => {
  console.log('通知数据服务已启动: http://127.0.0.1:' + PORT);
  console.log('存储文件:', STORE_FILE);
});
