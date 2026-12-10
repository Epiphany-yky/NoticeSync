/// 时间解析与格式化工具。
///
/// 后端的时间字段有两种形态（见 `项目计划.md`「统一数据格式」）：
/// - `time_text`：人类可读文本，例如 `11月8日 08:30-12:00`，可能为空；
/// - `start_time` / `end_time`：ISO 8601 字符串，可能为空；
/// - `created_at` / `updated_at`：ISO 8601，带时区后缀。
///
/// 客户端只做展示，不在本地猜测文本日期，避免与后端解析结果冲突。
library;

/// 解析后端返回的时间字符串，失败返回 null。
DateTime? parseNoticeTime(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return null;
  final parsed = DateTime.tryParse(text);
  if (parsed != null) return parsed.toLocal();
  // 兼容 `2026-11-08 08:30:00` 这类缺少 T 分隔符的写法。
  final normalized = text.replaceFirst(' ', 'T');
  return DateTime.tryParse(normalized)?.toLocal();
}

/// 去掉时分秒，得到当天零点，用于按天分组与比较。
DateTime dayStart(DateTime value) => DateTime(value.year, value.month, value.day);

/// 两个时间是否在同一天。
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// `2026-11-08`。
String formatIsoDate(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)}';
}

/// `2026-11-08T08:30`，用于 POST/PUT 的 ISO 字段。
String formatIsoMinute(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${formatIsoDate(value)}T${two(value.hour)}:${two(value.minute)}';
}

/// `11月8日`。
String formatMonthDay(DateTime value) => '${value.month}月${value.day}日';

/// `11月8日 08:30`。
String formatMonthDayTime(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${formatMonthDay(value)} ${two(value.hour)}:${two(value.minute)}';
}

/// `2026年11月`。
String formatYearMonth(DateTime value) => '${value.year}年${value.month}月';

/// 星期几，例如 `周六`。
String formatWeekday(DateTime value) {
  const names = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return names[(value.weekday - 1).clamp(0, 6)];
}

/// 相对今天的口语化描述：`今天`、`明天`、`3 天后`、`2 天前`。
String formatRelativeDay(DateTime target, {DateTime? now}) {
  final today = dayStart(now ?? DateTime.now());
  final diff = dayStart(target).difference(today).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  if (diff == 2) return '后天';
  if (diff > 0) return '$diff 天后';
  return '${-diff} 天前';
}

/// 距截止还有多久：`还剩 2 天 3 小时` / `已过期`。
String formatRemaining(DateTime target, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final diff = target.difference(current);
  if (diff.isNegative) return '已过期';
  if (diff.inDays >= 1) {
    final hours = diff.inHours % 24;
    return hours == 0 ? '还剩 ${diff.inDays} 天' : '还剩 ${diff.inDays} 天 $hours 小时';
  }
  if (diff.inHours >= 1) return '还剩 ${diff.inHours} 小时';
  if (diff.inMinutes >= 1) return '还剩 ${diff.inMinutes} 分钟';
  return '即将开始';
}
