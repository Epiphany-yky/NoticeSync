import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/models/notice.dart';
import 'package:notice_app/models/parsed_draft.dart';

void main() {
  test('解析后端标准 JSON', () {
    final notice = Notice.fromJson(<String, dynamic>{
      'id': '20261205-114200-8f3a',
      'category': '讲座宣讲类',
      'title': '中国高校GIS创新人物成长之路分论坛',
      'publisher': 'Epiphany',
      'content': '消息原文',
      'time_text': '11月8日 08:30-12:00',
      'start_time': '2026-11-08T08:30:00',
      'end_time': '2026-11-08T12:00:00',
      'location': '星湖楼305报告厅',
      'source': 'qq',
      'confidence': 'high',
      'status': 'published',
      'created_at': '2026-12-05T11:29:40+08:00',
      'updated_at': '2026-12-05T11:29:40+08:00',
    });

    expect(notice.id, '20261205-114200-8f3a');
    expect(notice.startAt, DateTime(2026, 11, 8, 8, 30));
    expect(notice.endAt, DateTime(2026, 11, 8, 12));
    expect(notice.isPublished, isTrue);
    expect(notice.sourceLabel, 'QQ 群');
    expect(notice.timeLabel, '11月8日 08:30-12:00');
  });

  test('缺失字段使用安全默认值', () {
    final notice = Notice.fromJson(<String, dynamic>{'id': 'n1', 'title': '只有标题'});

    expect(notice.category, '');
    expect(notice.status, Notice.statusPending);
    expect(notice.startAt, isNull);
    expect(notice.referenceTime, isNull);
    expect(notice.timeLabel, '时间待定');
    expect(notice.sourceLabel, '未知来源');
  });

  test('没有 time_text 时回退到结构化时间', () {
    final notice = Notice(
      id: 'n2',
      category: '文体活动类',
      title: '晚会',
      startTime: '2026-12-12T19:00:00',
    );

    expect(notice.timeLabel, '12月12日 19:00');
  });

  test('copyWith 只替换传入字段', () {
    const notice = Notice(id: 'n3', category: '管理公示类', title: '原标题');
    final updated = notice.copyWith(status: Notice.statusDiscarded, title: '新标题');

    expect(updated.id, 'n3');
    expect(updated.title, '新标题');
    expect(updated.status, Notice.statusDiscarded);
    expect(updated.category, '管理公示类');
  });

  test('toJson 字段与后端约定一致', () {
    final notice = Notice(
      id: 'n4',
      category: '奖助评定类',
      title: '助学金公示',
      timeText: '12月1日',
      startTime: '2026-12-01T09:00:00',
      status: Notice.statusPublished,
    );
    final json = notice.toJson();

    expect(json['time_text'], '12月1日');
    expect(json['start_time'], '2026-12-01T09:00:00');
    expect(json['status'], Notice.statusPublished);
    expect(json.containsKey('content'), isTrue);
  });

  test('解析建议的置信度文案', () {
    const draft = ParsedDraft(title: '讲座', confidence: 'low');
    expect(draft.confidenceLabel, '低置信度，请手动核对');

    final fromJson = ParsedDraft.fromJson(<String, dynamic>{
      'title': '讲座',
      'time_text': '11月8日',
      'confidence': 'high',
    });
    expect(fromJson.title, '讲座');
    expect(fromJson.timeText, '11月8日');
    expect(fromJson.confidence, 'high');
  });
}
