'use strict';

/*
 * 邮箱定时同步
 * - runOnce：遍历已绑定邮箱，按游标增量读取并写入待确认列表
 * - startScheduler / stopScheduler：供 server.js 进程内启动，单实例、防重入
 */

const credentials = require('./credentials');
const cursorStore = require('./cursor_store');
const preferences = require('../core/preferences');
const { scanInbox, parseMail, savePendingMail } = require('./qq_mail');

const DEFAULT_INTERVAL_MS = 45000;
const MIN_INTERVAL_MS = 30000;
const MAX_INTERVAL_MS = 60000;
const DEFAULT_LIMIT = 20;

let timer = null;
let running = false;
let stopped = true;
let currentIntervalMs = DEFAULT_INTERVAL_MS;
let activeRun = null;

function normalizeInterval(value) {
  const number = Number(value);
  if (!Number.isFinite(number) || number <= 0) return DEFAULT_INTERVAL_MS;
  return Math.min(MAX_INTERVAL_MS, Math.max(MIN_INTERVAL_MS, Math.round(number)));
}

function safeErrorMessage(error) {
  if (error instanceof credentials.MailCredentialError) return error.message;
  if (error && error.authenticationFailed) return '授权码无效或 IMAP 服务未开启';
  return '同步失败';
}

async function syncMailbox(store, binding, options) {
  const opts = options || {};
  const userId = binding.user_id;
  const email = binding.email;
  const auth = credentials.getCredential(userId, email);
  if (!auth) {
    return { email: credentials.maskEmail(email), scanned: 0, saved: 0, error: '凭证不存在，请重新绑定' };
  }

  const keywords = preferences.getKeywords(userId);
  const cursor = cursorStore.getCursor(userId, email);
  const batch = await scanInbox(auth, {
    limit: Number(opts.limit || DEFAULT_LIMIT),
    cursor
  });

  let saved = 0;
  for (const mail of batch.messages) {
    if (mail.reason || !mail.content) continue;
    const notice = await parseMail(mail.rawText, mail.meta, {
      useAI: opts.useAI !== false,
      collect: keywords.collect,
      filter: keywords.filter
    });
    if (!notice) continue;
    const result = savePendingMail(store, userId, auth, mail, notice);
    if (!result.duplicate) saved += 1;
  }

  cursorStore.setCursor(userId, email, batch.cursor);
  return {
    email: credentials.maskEmail(email),
    scanned: batch.messages.length,
    saved,
    cursor: batch.cursor
  };
}

async function runOnce(options) {
  const opts = options || {};
  if (!opts.store || typeof opts.store.insert !== 'function') {
    throw new Error('runOnce 需要可用的 store');
  }

  const results = [];
  for (const binding of credentials.listCredentials()) {
    try {
      results.push(await syncMailbox(opts.store, binding, opts));
    } catch (error) {
      results.push({
        email: credentials.maskEmail(binding.email),
        scanned: 0,
        saved: 0,
        error: safeErrorMessage(error)
      });
    }
  }
  return results;
}

// 绑定/解绑后由路由触发；与定时器共用同一轮任务，避免并发 IMAP 连接。
function requestRun(options) {
  if (activeRun) return activeRun;
  activeRun = runOnce(options).finally(() => {
    activeRun = null;
  });
  return activeRun;
}

function startScheduler(options) {
  const opts = options || {};
  if (!opts.store || typeof opts.store.insert !== 'function') {
    throw new Error('startScheduler 需要可用的 store');
  }
  if (!stopped) {
    return { started: false, intervalMs: currentIntervalMs };
  }

  stopped = false;
  currentIntervalMs = normalizeInterval(opts.intervalMs || process.env.EMAIL_SYNC_INTERVAL_MS);
  const useAI = opts.useAI !== false;
  const limit = Number(opts.limit || process.env.EMAIL_SYNC_LIMIT || DEFAULT_LIMIT);

  const tick = async () => {
    if (stopped) return;
    if (running) {
      timer = setTimeout(tick, currentIntervalMs);
      return;
    }
    running = true;
    try {
      const results = await requestRun({ store: opts.store, useAI, limit });
      const saved = results.reduce((sum, item) => sum + (item.saved || 0), 0);
      const failed = results.filter(item => item.error).length;
      if (saved || failed) {
        console.log(`[邮箱同步] 邮箱 ${results.length} 个，新增 ${saved} 条待确认${failed ? `，失败 ${failed} 个` : ''}`);
      }
    } catch {
      console.error('[邮箱同步] 本轮同步失败，将在下一轮重试');
    } finally {
      running = false;
      if (!stopped) timer = setTimeout(tick, currentIntervalMs);
    }
  };

  timer = setTimeout(tick, 3000);
  return { started: true, intervalMs: currentIntervalMs };
}

function stopScheduler() {
  stopped = true;
  if (timer) clearTimeout(timer);
  timer = null;
  running = false;
}

module.exports = { runOnce, requestRun, startScheduler, stopScheduler };
