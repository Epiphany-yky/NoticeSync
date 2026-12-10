import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/models/notice.dart';
import 'package:notice_app/utils/notice_filters.dart';

void main() {
  final now = DateTime(2026, 12, 10, 14);

  Notice notice({
    required String id,
    required DateTime? start,
    String title = '通知',
    String category = '讲座宣讲类',
    String status = Notice.statusPublished,
    String location = '星湖楼305报告厅',
  }) {
    return Notice(
      id: id,
      category: category,
      title: title,
      content: '$title 正文',
      location: location,
      startTime: start == null ? '' : _iso(start),
      status: status,
    );
  }

  test('临期只保留 7 天内、排除已过期与已忽略', () {
    final items = <Notice>[
      notice(id: 'today', start: now.add(const Duration(hours: 2))),
      notice(id: 'in5days', start: now.add(const Duration(days: 5))),
      notice(id: 'in10days', start: now.add(const Duration(days: 10))),
      notice(id: 'expired', start: now.subtract(const Duration(days: 2))),
      notice(id: 'discarded', start: now.add(const Duration(days: 1)), status: Notice.statusDiscarded),
    ];

    final result = NoticeFilters.upcoming(items, now: now);

    expect(result.map((item) => item.id), <String>['today', 'in5days']);
  });

  test('临期结果按时间升序', () {
    final items = <Notice>[
      notice(id: 'later', start: now.add(const Duration(days: 4))),
      notice(id: 'sooner', start: now.add(const Duration(hours: 3))),
      notice(id: 'middle', start: now.add(const Duration(days: 1))),
    ];

    final result = NoticeFilters.upcoming(items, now: now);

    expect(result.map((item) => item.id), <String>['sooner', 'middle', 'later']);
  });

  test('时间线按天分组，空时间的通知归到 1970 占位分组', () {
    final items = <Notice>[
      notice(id: 'a', start: DateTime(2026, 12, 10, 9)),
      notice(id: 'b', start: DateTime(2026, 12, 10, 16)),
      notice(id: 'c', start: DateTime(2026, 12, 11, 8)),
      notice(id: 'd', start: null),
    ];

    final grouped = NoticeFilters.groupByDay(items);

    expect(grouped[DateTime(2026, 12, 10)]!.length, 2);
    expect(grouped[DateTime(2026, 12, 11)]!.length, 1);
    expect(grouped[DateTime(1970)]!.length, 1);
  });

  test('按月份筛选只保留当月通知', () {
    final items = <Notice>[
      notice(id: 'dec', start: DateTime(2026, 12, 3, 9)),
      notice(id: 'nov', start: DateTime(2026, 11, 30, 9)),
    ];

    final result = NoticeFilters.inMonth(items, DateTime(2026, 12));

    expect(result.map((item) => item.id), <String>['dec']);
  });

  test('全部视图支持关键词、分类、状态组合筛选', () {
    final items = <Notice>[
      notice(id: '1', start: now, title: '补考安排通知', category: '学业考试类'),
      notice(id: '2', start: now, title: '竞赛报名开始', category: '学科竞赛类'),
      notice(id: '3', start: now, title: '讲座签到', category: '讲座宣讲类', status: Notice.statusPending),
      notice(id: '4', start: now, title: '讲座取消', category: '讲座宣讲类', status: Notice.statusDiscarded),
    ];

    expect(NoticeFilters.search(items, keyword: '讲座').map((item) => item.id), <String>['3']);
    expect(
      NoticeFilters.search(items, category: '学业考试类').map((item) => item.id),
      <String>['1'],
    );
    expect(
      NoticeFilters.search(items, status: Notice.statusPending).map((item) => item.id),
      <String>['3'],
    );
    expect(NoticeFilters.search(items, keyword: '不存在').length, 0);
  });

  test('统计待确认条数', () {
    final items = <Notice>[
      notice(id: '1', start: now, status: Notice.statusPending),
      notice(id: '2', start: now, status: Notice.statusPublished),
      notice(id: '3', start: now, status: Notice.statusPending),
    ];

    expect(NoticeFilters.countPending(items), 2);
  });
}

String _iso(DateTime value) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)}T${two(value.hour)}:${two(value.minute)}:00';
}
