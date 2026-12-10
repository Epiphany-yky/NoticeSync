'use strict';

const fs = require('node:fs');
const { createHash } = require('node:crypto');
const { setTimeout: delay } = require('node:timers/promises');
const { ImapFlow } = require('imapflow');
const { simpleParser } = require('mailparser');
const { processRawMessage } = require('../core/pipeline');

const DEFAULT_SUBJECT = '【测试】校园讲座通知';
const MAX_HEADERS = 50;
const DEFAULT_BATCH_SIZE = 20;
const POLL_INTERVAL_MS = 30000;
const MAX_MAIL_BYTES = 512 * 1024;
const MAX_BODY_LENGTH = 20000;

class MailReadError extends Error {}

async function withInbox(auth, callback) {
  const client = new ImapFlow({
    host: 'imap.qq.com',
    port: 993,
    secure: true,
    auth,
    logger: false,
    disableAutoIdle: true,
    connectionTimeout: 10000,
    greetingTimeout: 10000,
    socketTimeout: 15000
  });
  // Socket failures also emit an error event. The active command reports the failure.
  client.on('error', () => {});

  try {
    await client.connect();
    const inbox = await client.mailboxOpen('INBOX', { readOnly: true });
    return await callback(client, inbox);
  } finally {
    try {
      if (client.usable) await client.logout();
    } catch {
      // A disconnect during logout should not replace the result of the read.
    } finally {
      client.close();
    }
  }
}

async function findMatchingHeader(client, inbox, subject) {
  const expectedSubject = subject.trim().normalize();
  if (inbox.exists === 0) return { checked: 0 };

  const first = Math.max(1, inbox.exists - MAX_HEADERS + 1);
  const messages = await client.fetchAll(`${first}:${inbox.exists}`, { envelope: true });
  // Match decoded subjects locally so Chinese subject searches work on any IMAP charset.
  let uid;
  for (const message of messages) {
    if (message.envelope?.subject?.trim().normalize() === expectedSubject &&
        (uid === undefined || message.uid > uid)) {
      uid = message.uid;
    }
  }
  return { checked: messages.length, uid };
}

async function findRecentMail(auth, subject = DEFAULT_SUBJECT) {
  return withInbox(auth, (client, inbox) => findMatchingHeader(client, inbox, subject));
}

async function readMailFromInbox(client, inbox, uid, subject) {
  const metadata = await client.fetchOne(uid, { size: true }, { uid: true });
  if (!metadata) throw new MailReadError(`在收件箱中找不到邮件 UID ${uid}。`);
  if (!Number.isInteger(metadata.size) || metadata.size > MAX_MAIL_BYTES) {
    throw new MailReadError('邮件超过 512 KiB 或无法确认大小，请选择体积较小的邮件。');
  }

  const message = await client.fetchOne(uid, {
    source: { start: 0, maxLength: MAX_MAIL_BYTES + 1 }
  }, { uid: true });
  if (!message?.source?.length) throw new MailReadError('未能读取邮件正文。');
  if (message.source.length > MAX_MAIL_BYTES) {
    throw new MailReadError('邮件超过 512 KiB，请选择体积较小的邮件。');
  }

  let mail;
  try {
    mail = await simpleParser(message.source, { skipImageLinks: true, skipTextToHtml: true });
  } catch {
    throw new MailReadError('邮件格式无法解析。');
  }
  const title = mail.subject?.trim() || '';
  if (subject !== undefined && title.normalize() !== subject.trim().normalize()) {
    throw new MailReadError('邮件主题与预期不符，请核对 UID 和 -Subject 后重试。');
  }
  const content = mail.text?.trim() || '';
  if (!content && subject !== undefined) throw new MailReadError('邮件没有可读取的正文。');
  if (content.length > MAX_BODY_LENGTH) throw new MailReadError('邮件正文太长，请选择简短的通知邮件。');
  const messageTime = Number.isFinite(mail.date?.getTime()) ? mail.date.toISOString() : '';

  return {
    uid,
    uidValidity: String(inbox.uidValidity ?? ''),
    subject: title || '（无主题）',
    content,
    rawText: [title, content].filter(Boolean).join('\n'),
    attachments: mail.attachments?.length || 0,
    meta: {
      source: 'email',
      publisher: mail.from?.value?.[0]?.name || '',
      message_time: messageTime
    }
  };
}

async function readMail(auth, uid, subject = DEFAULT_SUBJECT) {
  if (!Number.isInteger(uid) || uid < 1 || uid > 4294967295) {
    throw new MailReadError('请传入有效的邮件 UID。');
  }
  return withInbox(auth, (client, inbox) => readMailFromInbox(client, inbox, uid, subject));
}

async function readLatestMatchingMail(auth, subject) {
  return withInbox(auth, async (client, inbox) => {
    const match = await findMatchingHeader(client, inbox, subject);
    if (match.uid === undefined) return match;
    return readMailFromInbox(client, inbox, match.uid, subject);
  });
}

async function selectBatchUids(client, inbox, lastUid, limit) {
  if (inbox.exists === 0) return [];

  let uids;
  if (lastUid === undefined) {
    const first = Math.max(1, inbox.exists - limit + 1);
    const headers = await client.fetchAll(`${first}:${inbox.exists}`, { envelope: true });
    uids = headers.map(header => header.uid);
  } else {
    const highestUid = Number(inbox.uidNext) - 1;
    if (Number.isInteger(highestUid) && highestUid <= lastUid) return [];
    const end = Number.isInteger(highestUid) ? highestUid : '*';
    uids = await client.search({ uid: `${lastUid + 1}:${end}` }, { uid: true }) || [];
  }

  // A UID range ending in * can include the previous UID when the mailbox has no new mail.
  return [...new Set(uids)].filter(uid => Number.isInteger(uid) && uid > (lastUid ?? 0))
    .sort((a, b) => a - b).slice(0, limit);
}

async function scanInbox(auth, { limit = DEFAULT_BATCH_SIZE, cursor } = {}) {
  if (!Number.isInteger(limit) || limit < 1 || limit > MAX_HEADERS) {
    throw new MailReadError('每批读取数量须在 1 至 50 之间。');
  }

  return withInbox(auth, async (client, inbox) => {
    const uidValidity = String(inbox.uidValidity ?? '');
    if (!/^[1-9]\d*$/.test(uidValidity)) {
      throw new MailReadError('无法确认收件箱的 UIDVALIDITY，请重新连接后重试。');
    }
    const lastUid = cursor?.uidValidity === uidValidity ? cursor.uid : undefined;
    const uids = await selectBatchUids(client, inbox, lastUid, limit);
    const messages = [];
    for (const uid of uids) {
      try {
        messages.push(await readMailFromInbox(client, inbox, uid));
      } catch (error) {
        if (!(error instanceof MailReadError)) throw error;
        messages.push({ uid, reason: error.message });
      }
    }
    return { cursor: { uidValidity, uid: uids.at(-1) ?? lastUid ?? 0 }, messages };
  });
}

async function parseMail(rawText, meta, options) {
  const opts = options || {};
  return processRawMessage(rawText, meta, {
    useAI: opts.useAI === true,
    collect: opts.collect || [],
    filter: opts.filter || []
  });
}

function normalizeTitle(title) {
  return String(title || '').replace(/[\s\p{P}\p{S}]/gu, '').toLowerCase();
}

function makeDedupKey(record) {
  const title = normalizeTitle(record && record.title);
  const m = String((record && record.time_text) || '').match(/(\d{1,2})月(\d{1,2})[日号]/);
  if (!title || !m) return null;
  return title + '|' + Number(m[1]) + '-' + Number(m[2]);
}

function findDuplicateForUser(store, userId, record) {
  if (!store || typeof store.list !== 'function') return null;
  const key = makeDedupKey(record);
  if (!key) return null;
  const owner = String(userId || '');
  return store.list({}).find(item =>
    String(item.user_id || '') === owner && makeDedupKey(item) === key
  ) || null;
}

function savePendingMail(store, userId, auth, mail, notice) {
  if (!store || typeof store.insert !== 'function') {
    throw new MailReadError('通知库不可用，无法写入待确认列表。');
  }
  if (!/^[1-9]\d*$/.test(mail.uidValidity)) {
    throw new MailReadError('无法确认收件箱的 UIDVALIDITY，请重新连接后重试。');
  }
  const owner = String(userId || '');
  const email = String(auth.user || '').toLowerCase();
  const mailIdentity = JSON.stringify([owner, email, 'INBOX', mail.uidValidity, mail.uid]);
  const id = 'qqmail-' + createHash('sha256').update(mailIdentity).digest('hex');
  const existing = store.findById(id);
  if (existing) return { id: existing.id, duplicate: true };

  const record = {
    ...notice,
    id,
    title: mail.subject,
    content: mail.content,
    source: 'email',
    status: 'pending'
  };
  if (owner) record.user_id = owner;

  const duplicate = findDuplicateForUser(store, owner, record);
  if (duplicate) return { id: duplicate.id, duplicate: true };

  const saved = store.insert(record);
  return { id: saved.id, duplicate: false };
}

async function importMail(auth, uid, subject, options) {
  const opts = options || {};
  const mail = await readMail(auth, uid, subject);
  const parsed = await parseMail(mail.rawText, mail.meta, { useAI: opts.useAI === true });
  if (!parsed) {
    console.log('这封邮件未识别为通知。');
    return;
  }
  const { id, duplicate } = savePendingMail(opts.store, opts.userId, auth, mail, parsed);
  console.log(duplicate
    ? `这封邮件已导入，已保留原通知（ID ${id}）。`
    : `邮件已解析并写入待确认列表（ID ${id}）。`);
}

async function summarizeBatch(auth, messages, parse, save) {
  const results = [];
  for (const mail of messages) {
    if (mail.reason) {
      results.push(mail);
      continue;
    }
    const { uid, subject, content, meta, attachments } = mail;
    const parsed = content ? await parse(mail.rawText, meta) : null;
    const notice = parsed ? {
      category: parsed.category,
      time_text: parsed.time_text,
      location: parsed.location,
      confidence: parsed.confidence
    } : null;
    const result = { uid, subject, content, ...meta, attachments, notice };
    if (!content) result.reason = '邮件没有可读取的正文。';
    if (save && parsed) {
      const { id, duplicate } = save(auth, mail, parsed);
      result.saved = id;
      result.duplicate = duplicate;
    }
    results.push(result);
  }
  return results;
}

async function syncMailbox(auth, options) {
  const opts = options || {};
  const limit = Number(opts.limit || DEFAULT_BATCH_SIZE);
  const watch = opts.watch === true;
  const useAI = opts.useAI === true;
  const parse = (rawText, meta) => parseMail(rawText, meta, { useAI });
  const save = opts.save
    ? (mailAuth, mail, notice) => savePendingMail(opts.store, opts.userId, mailAuth, mail, notice)
    : null;
  let cursor;
  do {
    try {
      const batch = await scanInbox(auth, { limit, cursor });
      const messages = await summarizeBatch(auth, batch.messages, parse, save);
      if (!watch || !cursor || messages.length) console.log(JSON.stringify({ messages }, null, 2));
      cursor = batch.cursor;
    } catch (error) {
      if (!watch || error instanceof MailReadError || error.authenticationFailed) throw error;
      console.error('本轮邮件同步失败，30 秒后重试。');
    }
    if (watch) await delay(POLL_INTERVAL_MS);
  } while (watch);
}

function reportNoMatch(checked) {
  console.log(`已连接 QQ 邮箱，在收件箱最近 ${checked} 封邮件中未找到该主题。`);
  process.exitCode = 2;
}

function readCredentials() {
  const envUser = String(process.env.QQ_MAIL_USER || '').trim();
  const envPass = String(process.env.QQ_MAIL_PASS || '').trim();
  if (envUser && envPass) return { user: envUser, pass: envPass };
  if (process.stdin.isTTY) {
    throw new MailReadError('请通过 QQ_MAIL_USER / QQ_MAIL_PASS 环境变量提供邮箱和授权码。');
  }
  let input;
  try {
    input = JSON.parse(fs.readFileSync(0, 'utf8'));
  } catch {
    throw new MailReadError('未读取到凭证，请设置 QQ_MAIL_USER / QQ_MAIL_PASS 环境变量。');
  }
  const user = input.user?.trim();
  const pass = input.pass?.trim();
  if (!user || !pass) throw new MailReadError('请输入完整的 QQ 邮箱地址和授权码。');
  return { user, pass };
}

async function main() {
  const auth = readCredentials();
  const [mode, firstArg, secondArg, ...otherArgs] = process.argv.slice(2);
  const extra = [secondArg, ...otherArgs].filter(Boolean);
  const flags = extra.filter(arg => arg.startsWith('--'));
  const positional = extra.filter(arg => !arg.startsWith('--'));
  const useAI = flags.includes('--ai');
  const userId = String(process.env.QQ_MAIL_USER_ID || 'local').trim() || 'local';

  if (mode === 'sync') {
    const save = flags.includes('--save');
    await syncMailbox(auth, {
      limit: Number(firstArg || DEFAULT_BATCH_SIZE),
      watch: flags.includes('--watch'),
      save,
      store: save ? require('../core/store') : undefined,
      userId,
      useAI
    });
    return;
  }
  if (mode === 'import') {
    await importMail(auth, Number(firstArg), positional[0] || DEFAULT_SUBJECT, {
      store: require('../core/store'),
      userId,
      useAI
    });
    return;
  }
  if (mode === 'preview') {
    const expectedSubject = positional[0] || DEFAULT_SUBJECT;
    const result = firstArg === 'latest'
      ? await readLatestMatchingMail(auth, expectedSubject)
      : await readMail(auth, Number(firstArg), expectedSubject);
    const { uid, checked, subject, content, meta } = result;
    if (uid === undefined) {
      reportNoMatch(checked);
      return;
    }
    console.log(JSON.stringify({ uid, subject, content, ...meta }, null, 2));
    return;
  }

  const result = await findRecentMail(auth, firstArg || DEFAULT_SUBJECT);
  if (result.uid !== undefined) {
    console.log(`已在 QQ 邮箱收件箱找到测试邮件（UID ${result.uid}）。`);
  } else {
    reportNoMatch(result.checked);
  }
}

if (require.main === module) {
  main().catch(error => {
    if (error instanceof MailReadError) {
      console.error(error.message);
    } else if (error.authenticationFailed) {
      console.error('QQ 邮箱未通过认证，请核对邮箱地址和授权码。');
    } else if (process.argv[2] === 'import' || process.argv[2] === 'sync') {
      console.error('邮件导入失败，请检查 IMAP 连接和通知库的写入权限后重试。');
    } else {
      console.error('收件检查失败，请确认 IMAP 服务已开启且网络可达。');
    }
    process.exitCode = 1;
  });
}

module.exports = { findRecentMail, readMail, scanInbox, parseMail, savePendingMail };
