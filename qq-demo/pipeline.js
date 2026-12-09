#!/usr/bin/env node
/*
 * 处理管道（Pipeline）——解析与状态决策
 * 流程：非通知过滤 → 规则解析 → 低质量交给 AI → 决定 status
 * 未来新增渠道（邮箱/公众号）时，复用本模块即可，无需改渠道适配器。
 */
'use strict';

const { parseNotice, isNonNotice } = require('./parser');
const { parseWithAI } = require('./aiParser');

const BAD_TITLE = /^(@全体成员|腾讯文档|\[群聊的聊天记录\]|统一回复)/;

function needAI(parsed) {
  return parsed.confidence !== 'high'
    || parsed.category === '其他'
    || !parsed.title
    || BAD_TITLE.test(parsed.title);
}

async function processRawMessage(rawText, meta) {
  meta = meta || {};
  const text = String(rawText || '').trim();

  // 1. 非通知过滤
  if (isNonNotice(text)) return null;

  // 2. 规则解析
  let parsed = parseNotice(text, { publisher: meta.publisher });
  parsed.start_time = '';
  parsed.end_time = '';

  // 3. AI 兜底
  if (needAI(parsed)) {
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
        confidence: ai.confidence || parsed.confidence
      };
      parsed.ai_used = true;
    } catch (e) {
      parsed.time_text = parsed.time_text || parsed.time || '';
      parsed.ai_used = false;
      parsed.ai_error = e.message;
    }
  } else {
    parsed.time_text = parsed.time || '';
    parsed.ai_used = false;
  }
  delete parsed.time;

  // 4. 状态决策
  parsed.status = parsed.confidence === 'high' ? 'published' : 'pending';

  // 5. 补齐渠道与元信息
  parsed.source = meta.source || 'unknown';
  parsed.group_id = meta.group_id;
  parsed.user_id = meta.user_id;
  parsed.message_time = meta.message_time;
  parsed.publisher = meta.publisher || parsed.publisher || '';
  parsed.created_at = new Date().toISOString();
  parsed.updated_at = parsed.created_at;

  return parsed;
}

module.exports = { processRawMessage };
