import 'dart:io';

import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:flutter/services.dart';

import '../models/notice.dart';

/// 日历与剪贴板相关能力。
///
/// 「单条加日历」方案见 `项目计划.md` 第四节：调起系统日历「新建事件」页，
/// 标题、时间、地点已预填，用户点保存，无需日历权限。
class CalendarService {
  CalendarService._();

  /// 调起系统日历新建事件，返回是否成功唤起。
  static Future<bool> addToCalendar(Notice notice) async {
    final start = notice.startAt;
    if (start == null) return false;
    final rawEnd = notice.endAt;
    final end = rawEnd != null && rawEnd.isAfter(start)
        ? rawEnd
        : start.add(const Duration(hours: 1));

    final event = Event(
      title: notice.title.isEmpty ? '校园通知' : notice.title,
      description: notice.content,
      location: notice.location,
      startDate: start,
      endDate: end,
      allDay: false,
    );
    return Add2Calendar.addEvent2Cal(event);
  }

  /// 把 ICS 文本写入应用临时目录，返回文件路径。
  static Future<String> writeCalendarFile(String content, String fileName) async {
    final directory = Directory.systemTemp;
    final file = File('${directory.path}${Platform.pathSeparator}$fileName');
    await file.writeAsString(content, flush: true);
    return file.path;
  }

  /// 复制通知全文到剪贴板。
  static Future<void> copyText(String text) => Clipboard.setData(ClipboardData(text: text));
}
