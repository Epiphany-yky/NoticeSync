#!/usr/bin/env node
/*
 * AI 解析兜底模块（云端大模型，OpenAI 兼容接口）
 * 默认 DeepSeek，可用环境变量切换：
 *   AI_API_KEY   必填，否则自动回退规则
 *   AI_API_BASE  默认 https://api.deepseek.com/v1
 *   AI_MODEL     默认 deepseek-chat
 *
 * 用法：
 *   node aiParser.js "消息原文"
 */
'use strict';

const AI_API_KEY = process.env.AI_API_KEY || '';
const AI_API_BASE = process.env.AI_API_BASE || 'https://ark.cn-beijing.volces.com/api/v3';
const AI_MODEL = process.env.AI_MODEL || 'doubao-seed-2-1-lite-260915';

const CATEGORIES = ['学业考试类', '学科竞赛类', '文体活动类', '奖助评定类', '管理公示类', '征集招新类', '讲座宣讲类', '其他'];

function buildSystemPrompt(collect, filter) {
  let prompt = '你是校园通知解析助手。从用户消息中提取通知信息，只输出一个 JSON 对象，不要输出任何其他文字。' +
    'JSON 字段：' +
    'category（只能从以下选一个：' + CATEGORIES.join('、') + '）、' +
    'title（通知主题，简短；优先取消息开头的活动/讲座/考试名称或【】《》中的标题，不要用人名当标题）、' +
    'time_text（时间原文或规范化文本，如"11月15日 14:00-17:00"）、' +
    'start_time（ISO 日期时间字符串，如"2026-11-15T14:00:00"，无法确定填空字符串）、' +
    'end_time（同上，无法确定填空字符串）、' +
    'location（地点，无法确定填空字符串）、' +
    'confidence（high/medium/low）、' +
    'is_notice（true/false，表示这条消息是否应该作为通知收集）。' +
    'is_notice 判断规则：广告、营销推广、优惠券、验证码、系统通知、垃圾邮件、无关闲聊输出 false。';
  if (filter && filter.length) {
    prompt += '消息命中以下任意过滤关键词时，is_notice 输出 false：' + filter.join('、') + '。';
  }
  if (collect && collect.length) {
    prompt += '用户只关心以下收集关键词，消息必须命中至少一个才输出 is_notice=true：' + collect.join('、') + '。';
  } else {
    prompt += '未配置收集关键词，按正常校园通知判断。';
  }
  prompt += '只输出 JSON。';
  return prompt;
}

function normalize(obj) {
  const r = {};
  r.category = CATEGORIES.includes(obj.category) ? obj.category : '其他';
  r.title = String(obj.title || '').trim();
  r.time_text = String(obj.time_text || '').trim();
  r.start_time = String(obj.start_time || '').trim();
  r.end_time = String(obj.end_time || '').trim();
  r.location = String(obj.location || '').trim();
  r.confidence = ['high', 'medium', 'low'].includes(obj.confidence) ? obj.confidence : 'medium';
  r.is_notice = obj.is_notice !== false;
  return r;
}

function stripCodeFence(s) {
  return String(s).replace(/```json/gi, '').replace(/```/g, '').trim();
}

async function parseWithAI(text, options) {
  if (!AI_API_KEY) {
    throw new Error('未配置 AI_API_KEY');
  }
  const opts = options || {};
  const reqBody = {
    model: AI_MODEL,
    temperature: 0,
    messages: [
      { role: 'system', content: buildSystemPrompt(opts.collect, opts.filter) },
      { role: 'user', content: String(text) }
    ]
  };
  // 豆包默认带深度思考，纯提取任务关掉，省 token
  if (AI_API_BASE.includes('volces')) {
    reqBody.thinking = { type: 'disabled' };
  }
  const res = await fetch(`${AI_API_BASE}/chat/completions`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${AI_API_KEY}`
    },
    body: JSON.stringify(reqBody)
  });
  if (!res.ok) {
    throw new Error('AI 接口返回 ' + res.status);
  }
  const data = await res.json();
  const content = data.choices && data.choices[0] && data.choices[0].message
    ? data.choices[0].message.content
    : '';
  const obj = JSON.parse(stripCodeFence(content));
  return normalize(obj);
}

module.exports = { parseWithAI };

if (require.main === module) {
  const text = process.argv.slice(2).join(' ') || '因为天气原因，原定11月12日下午的耐力测试取消，改在11月15日（周日）14:00-17:00进行，地点信息学部操场。';
  parseWithAI(text)
    .then(r => console.log(JSON.stringify(r, null, 2)))
    .catch(e => console.error('AI 解析失败:', e.message));
}
