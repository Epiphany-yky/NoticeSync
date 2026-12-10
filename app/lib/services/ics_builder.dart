import 'dart:convert';

import '../models/notice.dart';

/// 生成 ICS（iCalendar，RFC 5545）文本。
///
/// 用途见 `项目计划.md`「日历功能方案」：
/// - 「订阅整本日历」需要一份可被系统日历订阅的 ICS；
/// - 「单条加日历」走系统 Intent 新建事件（`calendar_service.dart`）。
///
/// 这里生成的 ICS 使用**本地浮动时间**（不带 Z 后缀），
/// 保证手机日历显示的是通知里的墙上时间，而不是被时区换算过的时间。
class IcsBuilder {
  IcsBuilder._();

  static const String _lineBreak = '\r\n';

  /// 生成整本日历，包含所有带开始时间的通知。
  static String buildCalendar(List<Notice> notices, {DateTime? generatedAt}) {
    final now = generatedAt ?? DateTime.now();
    final events = notices.where((notice) => notice.startAt != null).toList()
      ..sort((a, b) => a.startAt!.compareTo(b.startAt!));

    final buffer = StringBuffer();
    buffer.write('BEGIN:VCALENDAR');
    buffer.write(_lineBreak);
    buffer.write('VERSION:2.0');
    buffer.write(_lineBreak);
    buffer.write('PRODID:-//NoticeSync//校园通知//CN');
    buffer.write(_lineBreak);
    buffer.write('CALSCALE:GREGORIAN');
    buffer.write(_lineBreak);
    buffer.write('METHOD:PUBLISH');
    buffer.write(_lineBreak);
    buffer.write('X-WR-CALNAME:${escapeText('校园通知 · 通知同步')}');
    buffer.write(_lineBreak);
    buffer.write('X-WR-TIMEZONE:Asia/Shanghai');
    buffer.write(_lineBreak);
    buffer.write('X-WR-CALDESC:${escapeText('由「通知同步」App 导出的校园通知日历')}');
    buffer.write(_lineBreak);

    for (final notice in events) {
      buffer.write(buildEventBody(notice, generatedAt: now));
    }

    buffer.write('END:VCALENDAR');
    buffer.write(_lineBreak);
    return foldLines(buffer.toString());
  }

  /// 生成单条通知的 VEVENT（含 BEGIN/END），便于单独导出。
  static String buildEventBody(Notice notice, {DateTime? generatedAt}) {
    final start = notice.startAt;
    final buffer = StringBuffer();
    if (start == null) return buffer.toString();

    final now = generatedAt ?? DateTime.now();
    final rawEnd = notice.endAt;
    final end = rawEnd != null && rawEnd.isAfter(start)
        ? rawEnd
        : start.add(const Duration(hours: 1));

    buffer.write('BEGIN:VEVENT');
    buffer.write(_lineBreak);
    final uid = notice.id.isEmpty ? 'noticesync-${now.millisecondsSinceEpoch}' : notice.id;
    buffer.write('UID:$uid@noticesync');
    buffer.write(_lineBreak);
    buffer.write('DTSTAMP:${formatUtc(now)}');
    buffer.write(_lineBreak);
    buffer.write('DTSTART:${formatLocal(start)}');
    buffer.write(_lineBreak);
    buffer.write('DTEND:${formatLocal(end)}');
    buffer.write(_lineBreak);
    buffer.write('SUMMARY:${escapeText(notice.title.isEmpty ? '校园通知' : notice.title)}');
    buffer.write(_lineBreak);
    if (notice.location.trim().isNotEmpty) {
      buffer.write('LOCATION:${escapeText(notice.location)}');
      buffer.write(_lineBreak);
    }
    final description = StringBuffer();
    if (notice.timeText.trim().isNotEmpty) {
      description.write('时间：${notice.timeText.trim()}\n');
    }
    if (notice.publisher.trim().isNotEmpty) {
      description.write('发布人：${notice.publisher.trim()}\n');
    }
    if (notice.category.trim().isNotEmpty) {
      description.write('分类：${notice.category.trim()}\n');
    }
    if (notice.content.trim().isNotEmpty) {
      description.write('\n${notice.content.trim()}');
    }
    buffer.write('DESCRIPTION:${escapeText(description.toString())}');
    buffer.write(_lineBreak);
    if (notice.category.trim().isNotEmpty) {
      buffer.write('CATEGORIES:${escapeText(notice.category)}');
      buffer.write(_lineBreak);
    }
    buffer.write('STATUS:CONFIRMED');
    buffer.write(_lineBreak);
    buffer.write('TRANSP:OPAQUE');
    buffer.write(_lineBreak);
    buffer.write('END:VEVENT');
    buffer.write(_lineBreak);
    return buffer.toString();
  }

  /// 导出文件名：`noticesync_20261210_1400.ics`。
  static String suggestFileName(DateTime now) {
    String two(int value) => value.toString().padLeft(2, '0');
    return 'noticesync_${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}.ics';
  }

  /// RFC 5545 文本转义：反斜杠、分号、逗号、换行。
  static String escapeText(String value) {
    return value
        .replaceAll('\\', r'\\')
        .replaceAll(';', r'\;')
        .replaceAll(',', r'\,')
        .replaceAll('\r\n', r'\n')
        .replaceAll('\n', r'\n')
        .replaceAll('\r', r'\n');
  }

  /// 本地浮动时间：`20261108T083000`。
  static String formatLocal(DateTime value) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${value.year}${two(value.month)}${two(value.day)}'
        'T${two(value.hour)}${two(value.minute)}${two(value.second)}';
  }

  /// UTC 时间：`20261210T060000Z`。
  static String formatUtc(DateTime value) {
    final utc = value.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${utc.year}${two(utc.month)}${two(utc.day)}'
        'T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }

  /// 按 RFC 5545 折行：每个物理行不超过 75 个字节（UTF-8），续行以空格开头。
  ///
  /// 中文按字节计会超过 75，因此必须按字节切分，且不能切断多字节字符。
  static String foldLines(String content) {
    const maxOctets = 75;
    final output = StringBuffer();
    final lines = content.split(_lineBreak);
    // 原文以 CRLF 结尾时 split 会产生一个尾部空串，不能重复输出空行。
    if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
    for (final line in lines) {
      final chunks = _foldLine(line, maxOctets);
      for (var index = 0; index < chunks.length; index++) {
        if (index > 0) output.write(' ');
        output.write(chunks[index]);
        output.write(_lineBreak);
      }
    }
    return output.toString();
  }

  static List<String> _foldLine(String line, int maxOctets) {
    final chunks = <String>[];
    final current = StringBuffer();
    var octets = 0;
    for (final rune in line.runes) {
      final char = String.fromCharCode(rune);
      final size = utf8.encode(char).length;
      // 续行前面要补一个空格，可用字节数因此少 1。
      final limit = chunks.isEmpty ? maxOctets : maxOctets - 1;
      if (octets + size > limit) {
        chunks.add(current.toString());
        current.clear();
        octets = 0;
      }
      current.write(char);
      octets += size;
    }
    chunks.add(current.toString());
    return chunks;
  }
}
