#!/usr/bin/env node
/*
 * 处理管道（Pipeline）——AI 优先解析 + 状态决策
 * 流程：非通知过滤 → AI 解析（规则仅作 AI 失败兜底）→ 决定 status
 * 未来新增渠道（邮箱/公众号）时，复用本模块即可，无需改渠道适配器。
 */
'use strict';

const { parseNotice, isNonNotice } = require('./parser');
const { parseWithAI } = require('./aiParser');

async function processRawMessage(rawText, meta, options) {
  meta = meta || {};
  options = options || {};
  const useAI = options.useAI !== false;
  const collect = options.collect || [];
  const filter = options.filter || [];
  const text = String(rawText || '').trim();

  // 1. 便宜的非通知过滤（只挡闲聊，不做字段解析）
  if (isNonNotice(text)) return null;

  // 2. AI 优先解析；调用方可显式关闭 AI，直接走规则
  let parsed;
  if (useAI) {
    try {
      parsed = await parseWithAI(text, { collect, filter });
      parsed.ai_used = true;
      parsed.content = text;
      // AI 判定为垃圾/广告/不匹配关键词时，直接丢弃
      if (parsed.is_notice === false) return null;
    } catch (e) {
      // 3. AI 失败才回退规则解析
      parsed = parseNotice(text, { publisher: meta.publisher });
      parsed.ai_used = false;
      parsed.ai_error = e.message;
    }
  } else {
    parsed = parseNotice(text, { publisher: meta.publisher });
    parsed.ai_used = false;
  }
  parsed.time_text = parsed.time_text || parsed.time || '';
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
