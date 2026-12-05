#!/usr/bin/env node
/*
 * 纯规则通知解析器（第一版）
 * 输入：raw_message（消息原文） + meta（发布人、消息时间）
 * 输出：{ category, title, publisher, content, time, location, confidence }
 * 用法：可被 qq_listener.js require，也可命令行测试：
 *   node parser.js "消息原文"
 */
'use strict';

const CATEGORY_RULES = [
  { name: '学业考试类', keywords: ['补考', '期末考试', '考场', '测验', '作业提交', '资格考试', '成绩复核', '考试安排', '考试通知'] },
  { name: '学科竞赛类', keywords: ['竞赛报名', '竞赛获奖', '竞赛答辩', '竞赛材料', '竞赛培训', '证书补发', '数学建模', '学科竞赛', '获奖公示'] },
  { name: '文体活动类', keywords: ['晚会', '音乐节', '趣味运动会', '羽毛球赛', '球赛', '户外团建', '团建', '书画展', '社团表演', '体育赛事', '篮球赛', '足球赛', '运动会'] },
  { name: '奖助评定类', keywords: ['助学金', '困难补助', '评优', '荣誉称号', '励志奖学金', '奖学金公示', '补助发放', '材料补交', '奖学金'] },
  { name: '管理公示类', keywords: ['宿舍检查', '门禁', '体检通知', '名单公示', '纪律通报', '场地预约', '物资登记', '证件补办', '公示'] },
  { name: '征集招新类', keywords: ['作品征集', '问卷征集', '志愿者招募', '稿件征集', '社团招新', '队员招募', '意见征集', '招募', '招新', '征集'] },
  { name: '讲座宣讲类', keywords: ['宣讲', '分享会', '校招', '考研宣讲', '就业分享', '政策宣讲', '经验分享', '讲座'] }
];

const NON_NOTICE_RE = /^(统一回复|收到|谢谢|好的|明白|了解|辛苦|请问|ok|OK|好嘞|好的呢|\+1|收到收到)/;
const ONLY_MEDIA_RE = /^(\[图片\]|\[表情\]|\[视频\]|\[语音\]|\s)+$/;

function isNonNotice(text) {
  const t = String(text || '').trim();
  if (!t) return true;
  if (ONLY_MEDIA_RE.test(t)) return true;
  if (NON_NOTICE_RE.test(t)) return true;
  if (t.length <= 2) return true;
  return false;
}

function detectCategory(text) {
  for (const rule of CATEGORY_RULES) {
    for (const kw of rule.keywords) {
      if (text.includes(kw)) return rule.name;
    }
  }
  return '其他';
}

function extractTitle(text) {
  const lines = text.split(/\r?\n/).map(s => s.trim()).filter(Boolean);
  const m = text.match(/《([^》]{1,60})》/);
  if (m) return m[1].trim();
  const n = text.match(/【([^】]{1,60})】/);
  if (n) return n[1].trim();
  if (lines.length) return lines[0].slice(0, 60);
  return '';
}

function extractTime(text) {
  const parts = [];
  let dateStr = '';
  const mDate = text.match(/(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]/);
  if (mDate) {
    dateStr = `${Number(mDate[1])}月${Number(mDate[2])}日`;
    parts.push(dateStr);
  } else {
    const mDot = text.match(/(?<![\d.])(\d{1,2})\.(\d{1,2})(?![\d.])/);
    if (mDot) {
      dateStr = `${Number(mDot[1])}月${Number(mDot[2])}日`;
      parts.push(dateStr);
    }
  }
  const mRange = text.match(/(\d{1,2})\s*[：:]\s*(\d{2})\s*(?:[~～\-至])\s*(\d{1,2})\s*[：:]\s*(\d{2})/);
  if (mRange) parts.push(`${mRange[1]}:${mRange[2]}-${mRange[3]}:${mRange[4]}`);
  else {
    const mTime = text.match(/(\d{1,2})\s*[：:]\s*(\d{2})/);
    if (mTime) parts.push(`${mTime[1]}:${mTime[2]}`);
  }
  const rel = text.match(/今天|明天|今晚|本周[一二三四五六日天]|周[一二三四五六日天]/);
  if (rel && !mDate) parts.push(rel[0]);
  const deadline = text.match(/截止\s*(?:时间)?[：:]?\s*(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?/);
  if (deadline && !parts.includes(`${Number(deadline[1])}月${Number(deadline[2])}日`)) {
    parts.push(`截止${Number(deadline[1])}月${Number(deadline[2])}日`);
  }
  return parts.join(' ');
}

function extractLocation(text) {
  const lines = text.split(/\r?\n/).map(s => s.trim());
  for (const line of lines) {
    const m = line.match(/^地点\s*[：:]\s*(.{1,60})/);
    if (m) return m[1].trim();
  }
  const mInline = text.match(/地点[：:]\s*([^\n，。]{1,60})/);
  if (mInline) return mInline[1].trim();
  const mRoom = text.match(/[\u4e00-\u9fa5]{2,}(?:学部|楼|教)\s?\d+[-－]\d+/);
  if (mRoom) return mRoom[0];
  const mLoc = text.match(/[\u4e00-\u9fa5]{2,}(?:楼|馆|园|场|教室|报告厅|会议室|中心)[\u4e00-\u9fa5A-Za-z0-9\-]*/);
  if (mLoc) return mLoc[0];
  if (text.includes('线上')) return '线上';
  return '';
}

function parseNotice(rawMessage, meta) {
  meta = meta || {};
  const text = String(rawMessage || '').trim();
  const category = detectCategory(text);
  const title = extractTitle(text);
  const time = extractTime(text);
  const location = extractLocation(text);
  let confidence = 'low';
  if (time && location) confidence = 'high';
  else if (time || location) confidence = 'medium';

  return {
    category,
    title,
    publisher: meta.publisher || '',
    content: text,
    time,
    location,
    confidence,
    source: 'qq'
  };
}

module.exports = { parseNotice, detectCategory, isNonNotice };

if (require.main === module) {
  const text = process.argv.slice(2).join(' ') || '【讲座通知】12月8日19:00，信息学部1-303，李四教授作题为《多源遥感数据融合》的学术报告';
  console.log(JSON.stringify(parseNotice(text, { publisher: '测试' }), null, 2));
}
