#!/usr/bin/env node
/*
 * 通知数据服务 server.js
 * 接口：POST /api/parse、POST/GET/PUT/DELETE /api/notices、GET /api/pending
 * 依赖：store.js（数据访问）、pipeline.js（解析管道）
 * 用法：node server.js [端口，默认 3001]
 */
'use strict';

const http = require('http');
const store = require('./core/store');
const { processRawMessage } = require('./core/pipeline');
const auth = require('./core/auth');
const binding = require('./core/binding');

const PORT = Number(process.argv[2] || process.env.PORT || 3001);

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

function getAuthUser(req) {
  const h = req.headers['authorization'] || '';
  const m = h.match(/^Bearer\s+(.+)$/i);
  if (!m) return null;
  const payload = auth.verifyToken(m[1]);
  return payload ? payload.uid : null;
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const pathname = url.pathname;
  const method = req.method;

  // 注册
  if (pathname === '/api/auth/register' && method === 'POST') {
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    const r = auth.register(body.phone, body.password);
    if (r.error) return sendJson(res, 400, r);
    return sendJson(res, 201, r);
  }

  // 登录
  if (pathname === '/api/auth/login' && method === 'POST') {
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    const r = auth.login(body.phone, body.password);
    if (r.error) return sendJson(res, 400, r);
    return sendJson(res, 200, r);
  }

  // 以下群相关接口需要登录
  const uid = getAuthUser(req);

  if (pathname === '/api/groups' && method === 'GET') {
    if (!uid) return sendJson(res, 401, { error: '未登录' });
    return sendJson(res, 200, { groups: binding.listGroups() });
  }

  if (pathname === '/api/groups/mine' && method === 'GET') {
    if (!uid) return sendJson(res, 401, { error: '未登录' });
    return sendJson(res, 200, { groups: binding.listUserGroups(uid) });
  }

  if (pathname === '/api/groups/bind' && method === 'POST') {
    if (!uid) return sendJson(res, 401, { error: '未登录' });
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    if (!body.group_id) return sendJson(res, 400, { error: 'group_id 不能为空' });
    const r = binding.createBindCode(uid, body.group_id);
    return sendJson(res, 200, r);
  }

  // 粘贴文本 → 解析建议（不保存）
  if (pathname === '/api/parse' && method === 'POST') {
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    const text = String(body.text || '');
    if (!text.trim()) return sendJson(res, 400, { error: 'text 不能为空' });
    const parsed = await processRawMessage(text, {
      source: 'upload',
      publisher: body.publisher || ''
    });
    if (!parsed) return sendJson(res, 200, { parsed: null, non_notice: true });
    return sendJson(res, 200, { parsed });
  }

  // 列表
  if (pathname === '/api/notices' && method === 'GET') {
    const query = {
      status: url.searchParams.get('status') || undefined,
      category: url.searchParams.get('category') || undefined,
      keyword: url.searchParams.get('keyword') || undefined
    };
    return sendJson(res, 200, { notices: store.list(query) });
  }

  // 主动上传/确认入库
  if (pathname === '/api/notices' && method === 'POST') {
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    if (!body.title || !body.content) {
      return sendJson(res, 400, { error: 'title 和 content 不能为空' });
    }
    const record = {
      category: body.category,
      title: body.title,
      publisher: body.publisher,
      content: body.content,
      time_text: body.time_text,
      start_time: body.start_time,
      end_time: body.end_time,
      location: body.location,
      source: body.source || 'upload',
      confidence: body.confidence,
      status: body.status || 'pending'
    };
    const dup = store.findDuplicate(record);
    if (dup) return sendJson(res, 200, { notice: dup, duplicated: true });
    const saved = store.insert(record);
    return sendJson(res, 201, saved);
  }

  // 待确认列表
  if (pathname === '/api/pending' && method === 'GET') {
    return sendJson(res, 200, { notices: store.list({ status: 'pending' }) });
  }

  // 回看原文
  const mRaw = pathname.match(/^\/api\/notices\/([^/]+)\/raw$/);
  if (mRaw && method === 'GET') {
    const id = decodeURIComponent(mRaw[1]);
    const item = store.findById(id);
    if (!item) return sendJson(res, 404, { error: '通知不存在' });
    return sendJson(res, 200, { id: item.id, raw: item.content });
  }

  // 单条操作
  const mItem = pathname.match(/^\/api\/notices\/([^/]+)$/);
  if (mItem) {
    const id = decodeURIComponent(mItem[1]);
    const item = store.findById(id);
    if (!item) return sendJson(res, 404, { error: '通知不存在' });

    if (method === 'GET') {
      return sendJson(res, 200, item);
    }
    if (method === 'PUT') {
      let body = {};
      try { body = JSON.parse(await readBody(req)); } catch (_) {}
      const updated = store.update(id, body);
      return sendJson(res, 200, updated);
    }
    if (method === 'DELETE') {
      store.remove(id);
      return sendJson(res, 204, {});
    }
    return sendJson(res, 405, { error: 'Method Not Allowed' });
  }

  return sendJson(res, 404, { error: 'Not Found' });
});

server.listen(PORT, '127.0.0.1', () => {
  console.log('通知数据服务已启动: http://127.0.0.1:' + PORT);
});
