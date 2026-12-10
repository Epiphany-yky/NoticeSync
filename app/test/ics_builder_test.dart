import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/models/notice.dart';
import 'package:notice_app/services/ics_builder.dart';

void main() {
  Notice buildNotice({
    String id = 'n1',
    String title = '讲座通知',
    String start = '2026-11-08T08:30:00',
    String end = '2026-11-08T12:00:00',
    String location = '星湖楼305报告厅',
  }) {
    return Notice(
      id: id,
      category: '讲座宣讲类',
      title: title,
      publisher: 'Epiphany',
      content: '【讲座通知】11月8日 08:30-12:00，星湖楼305报告厅',
      timeText: '11月8日 08:30-12:00',
      startTime: start,
      endTime: end,
      location: location,
      source: 'qq',
      confidence: 'high',
      status: Notice.statusPublished,
    );
  }

  test('生成 VCALENDAR 基本结构并使用 CRLF 换行', () {
    final ics = IcsBuilder.buildCalendar(<Notice>[buildNotice()], generatedAt: DateTime(2026, 12, 10, 14));
    expect(ics.startsWith('BEGIN:VCALENDAR\r\n'), isTrue);
    expect(ics.contains('VERSION:2.0'), isTrue);
    expect(ics.endsWith('END:VCALENDAR\r\n'), isTrue);
    expect(ics.contains('BEGIN:VEVENT'), isTrue);
    expect(ics.contains('END:VEVENT'), isTrue);
  });

  test('使用本地浮动时间，不写 Z 后缀', () {
    final ics = IcsBuilder.buildCalendar(<Notice>[buildNotice()], generatedAt: DateTime(2026, 12, 10, 14));
    expect(ics.contains('DTSTART:20261108T083000'), isTrue);
    expect(ics.contains('DTEND:20261108T120000'), isTrue);
  });

  test('缺少结束时间时默认加 1 小时', () {
    final notice = buildNotice(end: '');
    final ics = IcsBuilder.buildCalendar(<Notice>[notice], generatedAt: DateTime(2026, 12, 10, 14));
    expect(ics.contains('DTEND:20261108T093000'), isTrue);
  });

  test('没有开始时间的通知不会写入事件', () {
    final notice = buildNotice(start: '', end: '');
    final ics = IcsBuilder.buildCalendar(<Notice>[notice], generatedAt: DateTime(2026, 12, 10, 14));
    expect(ics.contains('BEGIN:VEVENT'), isFalse);
    expect(ics.contains('END:VCALENDAR'), isTrue);
  });

  test('文本按 RFC 5545 转义分号、逗号与换行', () {
    expect(IcsBuilder.escapeText('a;b,c\nd'), r'a\;b\,c\nd');
    expect(IcsBuilder.escapeText(r'a\b'), r'a\\b');
  });

  test('中文长行按 UTF-8 字节折行，每行不超过 75 字节', () {
    final notice = buildNotice(
      title: '关于举办中国高校GIS创新人物成长之路分论坛的通知（第二轮）',
      location: '武汉大学信息学部星湖楼305报告厅',
    );
    final ics = IcsBuilder.buildCalendar(<Notice>[notice], generatedAt: DateTime(2026, 12, 10, 14));
    for (final line in ics.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: '超长行：$line');
    }
  });

  test('导出文件名包含日期与时分', () {
    expect(IcsBuilder.suggestFileName(DateTime(2026, 12, 10, 14, 5)), 'noticesync_20261210_1405.ics');
  });
}
