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

let emailSync = null;
let mailCredentials = null;
let emailSyncError = '';
try {
  emailSync = require('./email/sync');
  mailCredentials = require('./email/credentials');
} catch (error) {
  emailSyncError = error.message;
}

const PORT = Number(process.argv[2] || process.env.PORT || 3001);

function emailSyncEnabled() {
  return String(process.env.EMAIL_SYNC_ENABLED || 'true').toLowerCase() !== 'false';
}

function emailUseAI() {
  return String(process.env.EMAIL_USE_AI || 'true').toLowerCase() !== 'false';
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

  // 已绑定邮箱（脱敏）
  if (pathname === '/api/email/status' && method === 'GET') {
    if (!uid) return sendJson(res, 401, { error: '未登录' });
    if (!mailCredentials) return sendJson(res, 503, { error: '邮箱模块不可用' });
    const emails = mailCredentials.listCredentials()
      .filter(item => item.user_id === uid)
      .map(item => mailCredentials.maskEmail(item.email));
    return sendJson(res, 200, { email: emails[0] || '', emails });
  }

  // 绑定 QQ 邮箱：{ email, auth_code }
  if (pathname === '/api/email/bind' && method === 'POST') {
    if (!uid) return sendJson(res, 401, { error: '未登录' });
    if (!mailCredentials) return sendJson(res, 503, { error: '邮箱模块不可用' });
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    const email = String(body.email || '').trim();
    const authCode = String(body.auth_code || '').trim();
    if (!email || !authCode) {
      return sendJson(res, 400, { error: '邮箱和授权码不能为空' });
    }
    try {
      const result = await mailCredentials.bindMailbox(uid, email, authCode);
      // App 的绑定页按「一个用户一个邮箱」展示；绑定新邮箱即替换旧邮箱。
      const targetEmail = mailCredentials.normalizeEmail(email);
      for (const item of mailCredentials.listCredentials()) {
        if (item.user_id === uid && item.email !== targetEmail) {
          mailCredentials.unbindMailbox(uid, item.email);
        }
      }
      if (emailSync && emailSyncEnabled()) {
        emailSync.requestRun({ store, useAI: emailUseAI() }).catch(() => {
          console.error('[邮箱同步] 绑定后的首次同步失败，将在下一轮重试');
        });
      }
      return sendJson(res, 200, { bound: true, email: result.email });
    } catch (error) {
      if (error instanceof mailCredentials.MailCredentialError) {
        return sendJson(res, 400, { error: error.message });
      }
      console.error('[邮箱绑定] 未预期错误');
      return sendJson(res, 500, { error: '邮箱绑定失败，请稍后重试' });
    }
  }

  // 解绑邮箱：App 的 DELETE 不带 body，因此缺省解绑当前用户全部邮箱。
  if (pathname === '/api/email/unbind' && method === 'DELETE') {
    if (!uid) return sendJson(res, 401, { error: '未登录' });
    if (!mailCredentials) return sendJson(res, 503, { error: '邮箱模块不可用' });
    let body = {};
    try { body = JSON.parse(await readBody(req)); } catch (_) {}
    const raw = String(body.email || '').trim();
    const mine = mailCredentials.listCredentials().filter(item => item.user_id === uid);
    if (mine.length === 0) return sendJson(res, 200, { unbound: false, email: '' });

    let targets = mine;
    if (raw) {
      const normalized = raw.toLowerCase();
      const found = mine.find(item => item.email === normalized) ||
        mine.find(item => mailCredentials.maskEmail(item.email).toLowerCase() === normalized);
      if (!found) return sendJson(res, 400, { error: '未找到要解绑的邮箱' });
      targets = [found];
    }

    try {
      for (const item of targets) {
        mailCredentials.unbindMailbox(uid, item.email);
      }
      const emails = targets.map(item => mailCredentials.maskEmail(item.email));
      return sendJson(res, 200, {
        unbound: true,
        email: emails.length === 1 ? emails[0] : ''
      });
    } catch {
      console.error('[邮箱解绑] 未预期错误');
      return sendJson(res, 500, { error: '邮箱解绑失败，请稍后重试' });
    }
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

  if (!emailSyncEnabled()) {
    console.log('邮箱定时同步未启用（EMAIL_SYNC_ENABLED=false）');
  } else if (!emailSync) {
    console.log('邮箱定时同步未启动：' + (emailSyncError || '邮箱模块不可用'));
  } else {
    const useAI = emailUseAI();
    const started = emailSync.startScheduler({
      store,
      intervalMs: Number(process.env.EMAIL_SYNC_INTERVAL_MS || 45000),
      useAI
    });
    console.log(`邮箱定时同步已启动：间隔 ${Math.round(started.intervalMs / 1000)} 秒`);
  }
});

function shutdown() {
  if (emailSync) emailSync.stopScheduler();
  server.close(() => process.exit(0));
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
