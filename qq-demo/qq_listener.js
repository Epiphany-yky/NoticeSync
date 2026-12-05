#!/usr/bin/env node
/*
 * QQ 群消息监听 Demo（Satori WebSocket 客户端）
 * 对接 LuckyLillia 的 Satori 协议端。
 *
 * LuckyLillia 设置：
 *   Satori 监听地址 = 127.0.0.1，端口 = 5600（Token 留空）
 *
 * 用法：
 *   node qq_listener.js [ws地址]     默认 ws://127.0.0.1:5600/v1/events
 *   SATORI_TOKEN=xxx node qq_listener.js   （如设置了 Satori Token）
 *
 * 成员白名单：members.txt 每行一个 QQ 号，留空监听所有人
 * 输出：控制台打印 + 追加写入 data/qq_events.jsonl
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { parseNotice, isNonNotice } = require('./parser');
const { parseWithAI } = require('./aiParser');

const WS_URL = process.argv[2] || process.env.SATORI_WS || 'ws://127.0.0.1:5600/v1/events';
const TOKEN = process.env.SATORI_TOKEN || '';

const DATA_DIR = path.join(__dirname, 'data');
const EVENTS_FILE = path.join(DATA_DIR, 'qq_events.jsonl');
const PARSED_FILE = path.join(DATA_DIR, 'parsed_notices.jsonl');
const MEMBERS_FILE = path.join(__dirname, 'members.txt');

function loadMembers() {
  if (!fs.existsSync(MEMBERS_FILE)) return new Set();
  const set = new Set();
  const text = fs.readFileSync(MEMBERS_FILE, 'utf8');
  for (const line of text.split(/\r?\n/)) {
    const t = line.trim();
    if (t && !t.startsWith('#')) set.add(String(t));
  }
  return set;
}

const members = loadMembers();

function appendEvent(obj) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.appendFileSync(EVENTS_FILE, JSON.stringify(obj) + '\n', 'utf8');
}

function appendParsed(obj) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.appendFileSync(PARSED_FILE, JSON.stringify(obj) + '\n', 'utf8');
}

function fmtTime(ts) {
  const d = new Date(Number(ts) * 1000);
  return d.toLocaleString('zh-CN', { hour12: false });
}

async function onMessageCreated(ev) {
  const channel = ev.channel || {};
  if (channel.type === 1) return; // 私聊跳过，只看群/频道
  const userId = String((ev.user && ev.user.id) || '');
  if (members.size > 0 && !members.has(userId)) return;

  const user = ev.user || {};
  const name = user.nick || user.name || userId;
  const guild = ev.guild || {};
  const groupId = guild.id || channel.id;
  const content = (ev.message && ev.message.content) || '';
  let ts = Number(ev.timestamp || (ev.message && ev.message.created_at) || Date.now());
  if (ts > 1000000000000) {
    ts = Math.floor(ts / 1000); // 毫秒 → 秒
  } else if (ts < 1000000000) {
    ts = Math.floor(Date.now() / 1000); // 异常小值，兜底用当前时间
  }

  const record = {
    protocol: 'satori',
    group_id: groupId,
    user_id: userId,
    name,
    time: ts,
    time_text: fmtTime(ts),
    message_id: ev.message && ev.message.id,
    raw_message: content,
    raw_event: ev
  };
  console.log(`[群消息] 群=${record.group_id} 用户=${record.name}(${record.user_id}) 时间=${record.time_text}`);
  console.log(`   ${record.raw_message}`);
  appendEvent(record);

  if (isNonNotice(record.raw_message)) {
    console.log('[过滤] 非通知消息，已忽略');
    return;
  }

  let parsed = parseNotice(record.raw_message, { publisher: record.name });
  parsed.start_time = '';
  parsed.end_time = '';
  const badTitle = /^(@全体成员|腾讯文档|\[群聊的聊天记录\]|统一回复)/;
  const needAI = parsed.confidence !== 'high'
    || parsed.category === '其他'
    || !parsed.title
    || badTitle.test(parsed.title);
  if (needAI) {
    try {
      const ai = await parseWithAI(record.raw_message);
      parsed = {
        ...parsed,
        category: ai.category !== '其他' ? ai.category : parsed.category,
        title: ai.title || parsed.title,
        time_text: ai.time_text || parsed.time || '',
        start_time: ai.start_time || '',
        end_time: ai.end_time || '',
        location: ai.location || parsed.location,
        confidence: ai.confidence || parsed.confidence
      };
      console.log('[AI兜底] 已用大模型解析');
    } catch (e) {
      parsed.time_text = parsed.time_text || parsed.time || '';
      console.log('[AI兜底] 未启用或失败，使用规则结果:', e.message);
    }
  } else {
    parsed.time_text = parsed.time || '';
  }
  parsed.group_id = record.group_id;
  parsed.user_id = record.user_id;
  parsed.message_time = record.time_text;
  parsed.publisher = record.name;
  appendParsed(parsed);
  console.log(`[解析] 类型=${parsed.category} | 主题=${parsed.title} | 时间=${parsed.time_text} | 地点=${parsed.location} | 置信=${parsed.confidence}`);
}

function connect() {
  const url = TOKEN ? WS_URL + (WS_URL.includes('?') ? '&' : '?') + 'token=' + encodeURIComponent(TOKEN) : WS_URL;
  console.log('正在连接 Satori:', url);

  const ws = new WebSocket(url);

  ws.addEventListener('open', () => {
    console.log('Satori 已连接，发送鉴权包 op=3 ...');
    ws.send(JSON.stringify({ op: 3 }));
  });

  ws.addEventListener('message', (e) => {
    let data;
    try {
      data = JSON.parse(e.data);
    } catch (err) {
      console.error('[非JSON消息]', String(e.data).slice(0, 200));
      return;
    }
    // Satori WS: op=0 事件, op=1 ping, op=3 identify
    if (data.op === 1) {
      try { ws.send(JSON.stringify({ op: 2 })); } catch (_) {}
      return;
    }
    if (data.op !== 0) return;
    if (data.body && data.body.type === 'message-created') onMessageCreated(data.body);
    else if (data.type === 'message-created') onMessageCreated(data);
  });

  ws.addEventListener('close', (e) => {
    console.log(`Satori 连接断开 (code=${e.code})，3 秒后重连...`);
    setTimeout(connect, 3000);
  });

  ws.addEventListener('error', (e) => {
    console.error('Satori 连接错误:', e.message || e);
  });
}

console.log('成员白名单:', members.size ? [...members].join(', ') : '未启用（监听所有人）');
console.log('事件落盘:', EVENTS_FILE);
connect();
