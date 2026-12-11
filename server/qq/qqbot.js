#!/usr/bin/env node
/*
 * QQ 官方机器人直连适配器（替代 LuckyLillia/Satori）
 * 直连官方 WebSocket 网关，接收群消息，交给 pipeline 解析后写入通知库。
 *
 * 配置：
 *   QQ_APP_ID / QQ_APP_SECRET 环境变量，或同目录 config.local.json
 *   例如 config.local.json：{ "appId": "1906620337", "appSecret": "..." }
 *
 * 用法：
 *   node qqbot.js
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { processRawMessage } = require('../core/pipeline');
const store = require('../core/store');
const binding = require('../core/binding');
const preferences = require('../core/preferences');

const WS_URL = 'wss://api.sgroup.qq.com/websocket';
const TOKEN_URL = 'https://bots.qq.com/app/getAppAccessToken';
const INTENTS = 1 << 25; // GROUP_AND_C2C_EVENT：群聊消息 + @消息

const DATA_DIR = path.join(__dirname, '..', 'data');
const EVENTS_FILE = path.join(DATA_DIR, 'qq_events.jsonl');
const CONFIG_FILE = path.join(__dirname, 'config.local.json');

function loadConfig() {
  const cfg = {
    appId: process.env.QQ_APP_ID || '',
    appSecret: process.env.QQ_APP_SECRET || ''
  };
  if ((!cfg.appId || !cfg.appSecret) && fs.existsSync(CONFIG_FILE)) {
    try {
      const local = JSON.parse(fs.readFileSync(CONFIG_FILE, 'utf8'));
      cfg.appId = cfg.appId || local.appId;
      cfg.appSecret = cfg.appSecret || local.appSecret;
    } catch (_) {}
  }
  return cfg;
}

const cfg = loadConfig();

let accessToken = '';
let tokenExpireAt = 0;

async function getAccessToken() {
  if (accessToken && Date.now() < tokenExpireAt - 60 * 1000) return accessToken;
  const res = await fetch(TOKEN_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ appId: cfg.appId, clientSecret: cfg.appSecret })
  });
  if (!res.ok) throw new Error('获取 access_token 失败: ' + res.status);
  const data = await res.json();
  accessToken = data.access_token;
  tokenExpireAt = Date.now() + Number(data.expires_in || 7200) * 1000;
  console.log('已获取 access_token，有效期至', new Date(tokenExpireAt).toLocaleTimeString());
  return accessToken;
}

function appendEvent(obj) {
  fs.mkdirSync(DATA_DIR, { recursive: true });
  fs.appendFileSync(EVENTS_FILE, JSON.stringify(obj) + '\n', 'utf8');
}

function fmtTime(ts) {
  const d = new Date(ts);
  return d.toLocaleString('zh-CN', { hour12: false });
}

function stripTags(text) {
  return String(text)
    .replace(/<faceType=[^>]*>/g, '')
    .replace(/<@!?\S+>/g, '')
    .trim();
}

// 官方 API 获取群名（仅白名单机器人可用，失败返回空）
async function fetchGroupName(groupId) {
  try {
    const token = await getAccessToken();
    const res = await fetch(`https://api.sgroup.qq.com/v2/groups/${encodeURIComponent(groupId)}/info`, {
      headers: { Authorization: 'QQBot ' + token }
    });
    if (!res.ok) return '';
    const data = await res.json();
    return String(data.group_name || '').trim();
  } catch (_) {
    return '';
  }
}

// 给没有名字的群补真群名
async function refreshGroupNames() {
  const unnamed = binding.listGroups().filter(g => !g.name);
  for (const g of unnamed) {
    const name = await fetchGroupName(g.group_id);
    if (name) {
      binding.ensureGroup(g.group_id, name);
      console.log(`[群名] ${g.group_id} -> ${name}`);
    }
  }
}

async function handleGroupMessage(d) {
  const groupId = d.group_openid || '';

  // 群消息自动登记（官方无「群列表」接口，用事件/消息兜底）
  if (groupId) binding.ensureGroup(groupId, '');

  // 群采集开关：关闭的群直接忽略，不解析不入库
  if (groupId && !binding.getGroupEnabled(groupId)) {
    console.log(`[过滤] 群 ${groupId} 已关闭采集，忽略该消息`);
    return;
  }

  const author = d.author || {};
  const userId = String(author.id || '');
  const name = author.username || author.id || userId;
  const content = String(d.content || '');
  const timeText = d.timestamp ? fmtTime(new Date(d.timestamp).getTime()) : fmtTime(Date.now());

  const record = {
    protocol: 'qq-official',
    group_id: groupId,
    user_id: userId,
    name,
    time_text: timeText,
    message_id: d.id,
    raw_message: content,
    raw_event: d
  };
  console.log(`[群消息] 群=${record.group_id} 用户=${record.name}(${record.user_id}) 时间=${record.time_text}`);
  console.log(`   ${record.raw_message}`);
  appendEvent(record);

  const stripped = stripTags(content);

  // 绑定码消息：@机器人 绑定 123456
  const bindMatch = stripped.match(/^绑定\s*(\d{6})$/);
  if (bindMatch) {
    const boundUser = binding.consumeBindCode(groupId, bindMatch[1]);
    console.log(boundUser ? `[绑定] 成功：用户 ${boundUser} 已绑定群 ${groupId}` : '[绑定] 绑定码无效或已过期');
    return;
  }

  const notice = await processRawMessage(stripped, {
    source: 'qq',
    publisher: name,
    group_id: groupId,
    user_id: userId,
    message_time: timeText
  }, {
    collect: preferences.getGlobalKeywords().collect,
    filter: preferences.getGlobalKeywords().filter
  });
  if (!notice) {
    console.log('[过滤] 非通知消息，已忽略');
    return;
  }
  const dup = store.findDuplicate(notice);
  if (dup) {
    console.log(`[去重] 重复通知，已跳过：${notice.title}`);
    return;
  }
  store.insert(notice);
  console.log(`[解析] 类型=${notice.category} | 主题=${notice.title} | 时间=${notice.time_text} | 地点=${notice.location} | 置信=${notice.confidence} | 状态=${notice.status}`);
}

let ws = null;
let heartbeatTimer = null;
let lastSeq = 0;
let heartbeatInterval = 41250;

function send(obj) {
  if (ws && ws.readyState === 1) ws.send(JSON.stringify(obj));
}

function startHeartbeat() {
  if (heartbeatTimer) clearInterval(heartbeatTimer);
  heartbeatTimer = setInterval(() => {
    send({ op: 1, d: lastSeq });
  }, heartbeatInterval);
}

async function connect() {
  if (!cfg.appId || !cfg.appSecret) {
    console.error('缺少 QQ_APP_ID / QQ_APP_SECRET，请在 server/qq/config.local.json 或环境变量中配置');
    return;
  }
  try {
    const token = await getAccessToken();
    console.log('正在连接 QQ 官方网关...');
    ws = new WebSocket(WS_URL);

    ws.addEventListener('open', () => {
      console.log('WebSocket 已连接，等待 Hello...');
    });

    ws.addEventListener('message', (e) => {
      let payload;
      try { payload = JSON.parse(e.data); } catch (_) { return; }
      const op = payload.op;
      const d = payload.d || {};
      if (payload.s) lastSeq = payload.s;

      if (op === 10) { // Hello
        heartbeatInterval = d.heartbeat_interval || 41250;
        console.log('收到 Hello，发送 Identify...');
        send({
          op: 2,
          d: {
            token: 'QQBot ' + token,
            intents: INTENTS,
            shard: [0, 1],
            properties: { $os: 'windows', $browser: 'notice_sync', $device: 'notice_sync' }
          }
        });
        startHeartbeat();
      } else if (op === 11) { // Heartbeat ACK
        // ignore
      } else if (op === 0) { // Dispatch
        const t = payload.t;
        console.log('[事件] ' + t + (d.group_openid ? ' 群=' + d.group_openid : ''));
        if (t === 'READY') {
          console.log('鉴权成功，机器人就绪，开始接收群消息');
          refreshGroupNames().catch(() => {});
        } else if (t === 'GROUP_AT_MESSAGE_CREATE' || t === 'GROUP_MESSAGE_CREATE') {
          handleGroupMessage(d);
        } else if (t === 'GROUP_ADD_ROBOT') {
          const gid = d.group_openid || '';
          if (gid) {
            binding.ensureGroup(gid, '');
            console.log('[群事件] 机器人被加入群：' + gid);
            refreshGroupNames().catch(() => {});
          }
        }
      } else if (op === 7 || op === 9) {
        console.log('网关要求重连 (op=' + op + ')');
        ws.close();
      }
    });

    ws.addEventListener('close', (e) => {
      console.log(`连接断开 (code=${e.code})，3 秒后重连...`);
      if (heartbeatTimer) clearInterval(heartbeatTimer);
      setTimeout(connect, 3000);
    });

    ws.addEventListener('error', (e) => {
      console.error('WebSocket 错误:', e.message || e);
    });
  } catch (e) {
    console.error('连接失败:', e.message, '，3 秒后重试...');
    setTimeout(connect, 3000);
  }
}

connect();
