import 'dart:collection';

import '../app_config.dart';
import '../models/notice.dart';
import '../utils/date_time_utils.dart';

/// 首页三视图（临期 / 时间线 / 全部）的筛选规则。
///
/// 规则来源：`项目计划.md`「完整流程 · 5 日常使用」——
/// 临期 = 7 天内截止（无截止时间则看开始时间）；时间线 = 按日历排列；全部 = 可筛选搜索。
class NoticeFilters {
  NoticeFilters._();

  /// 所有视图都先排除「已忽略」的通知。
  static List<Notice> visible(List<Notice> notices) {
    return notices.where((notice) => !notice.isDiscarded).toList(growable: false);
  }

  /// 临期：截止时间落在 [今天 - 12 小时, 今天 + 7 天) 内，按截止时间升序。
  static List<Notice> upcoming(List<Notice> notices, {DateTime? now, int days = AppConfig.upcomingWindowDays}) {
    final current = now ?? DateTime.now();
    final lowerBound = current.subtract(const Duration(hours: 12));
    final upperBound = current.add(Duration(days: days));
    final result = visible(notices).where((notice) {
      final time = notice.deadlineTime;
      if (time == null) return false;
      return time.isAfter(lowerBound) && time.isBefore(upperBound);
    }).toList();
    result.sort((a, b) => a.deadlineTime!.compareTo(b.deadlineTime!));
    return result;
  }

  /// 时间线：按「参考时间」分组，返回按日期升序的映射。
  static Map<DateTime, List<Notice>> groupByDay(List<Notice> notices) {
    final grouped = SplayTreeMap<DateTime, List<Notice>>();
    for (final notice in visible(notices)) {
      final time = notice.referenceTime;
      final key = time == null ? DateTime(1970) : dayStart(time);
      grouped.putIfAbsent(key, () => <Notice>[]).add(notice);
    }
    for (final entry in grouped.entries) {
      entry.value.sort((a, b) {
        final left = a.referenceTime;
        final right = b.referenceTime;
        if (left == null || right == null) return 0;
        return left.compareTo(right);
      });
    }
    return grouped;
  }

  /// 某个自然月内的通知，用于时间线顶部月份切换。
  static List<Notice> inMonth(List<Notice> notices, DateTime month) {
    return visible(notices).where((notice) {
      final time = notice.referenceTime;
      if (time == null) return false;
      return time.year == month.year && time.month == month.month;
    }).toList();
  }

  /// 「全部」视图的本地筛选：关键词 + 分类 + 状态。
  static List<Notice> search(
    List<Notice> notices, {
    String keyword = '',
    String category = '',
    String status = '',
  }) {
    final query = keyword.trim().toLowerCase();
    return visible(notices).where((notice) {
      if (category.isNotEmpty && notice.category != category) return false;
      if (status.isNotEmpty && notice.status != status) return false;
      if (query.isEmpty) return true;
      final haystack = '${notice.title} ${notice.content} ${notice.location} ${notice.publisher}'.toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  /// 首页统计：临期条数与待确认条数，用于导航角标。
  static int countPending(List<Notice> notices) => notices.where((notice) => notice.isPending).length;
}
