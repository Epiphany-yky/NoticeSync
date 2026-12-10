import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/main.dart';
import 'package:notice_app/models/app_user.dart';
import 'package:notice_app/models/bind_code.dart';
import 'package:notice_app/models/notice.dart';
import 'package:notice_app/models/notice_group.dart';
import 'package:notice_app/models/parsed_draft.dart';
import 'package:notice_app/services/api_client.dart';
import 'package:notice_app/services/session_store.dart';
import 'package:notice_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 用内存数据替代真实 HTTP，保证 widget 测试不依赖后端。
class _FakeApi implements NoticeApi {
  _FakeApi({this.notices = const <Notice>[]});

  List<Notice> notices;

  @override
  String baseUrl = 'http://127.0.0.1:3001';

  @override
  String? token;

  @override
  Future<AuthResult> login(String phone, String password) async {
    token = 'fake-token';
    return AuthResult(token: 'fake-token', user: AppUser(id: 'u1', phone: phone));
  }

  @override
  Future<AppUser> register(String phone, String password) async {
    return AppUser(id: 'u1', phone: phone);
  }

  @override
  Future<List<Notice>> fetchNotices({String? status, String? category, String? keyword}) async {
    return notices;
  }

  @override
  Future<List<Notice>> fetchPending() async {
    return notices.where((notice) => notice.isPending).toList();
  }

  @override
  Future<Notice> fetchNotice(String id) async {
    return notices.firstWhere((notice) => notice.id == id);
  }

  @override
  Future<Notice> updateNotice(String id, Map<String, dynamic> patch) async {
    final index = notices.indexWhere((notice) => notice.id == id);
    final updated = notices[index].copyWith(status: patch['status'] as String?);
    notices[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteNotice(String id) async {
    notices = notices.where((notice) => notice.id != id).toList();
  }

  @override
  Future<String> fetchRawText(String id) async {
    return notices.firstWhere((notice) => notice.id == id).content;
  }

  @override
  Future<ParsedDraft?> parseText(String text, {String publisher = ''}) async {
    return const ParsedDraft(title: '识别出的标题', category: '讲座宣讲类', confidence: 'high');
  }

  @override
  Future<NoticeCreateResult> createNotice(Map<String, dynamic> payload) async {
    final created = Notice(
      id: 'new',
      category: (payload['category'] ?? '').toString(),
      title: (payload['title'] ?? '').toString(),
      content: (payload['content'] ?? '').toString(),
      status: Notice.statusPublished,
      source: 'upload',
    );
    notices = <Notice>[created, ...notices];
    return NoticeCreateResult(notice: created);
  }

  @override
  Future<List<NoticeGroup>> fetchGroups() async => const <NoticeGroup>[];

  @override
  Future<List<NoticeGroup>> fetchMyGroups() async => const <NoticeGroup>[];

  @override
  Future<BindCode> requestBindCode(String groupId) async {
    return BindCode(code: '123456', expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }
}

Notice _buildNotice() {
  final start = DateTime.now().add(const Duration(days: 2));
  String two(int value) => value.toString().padLeft(2, '0');
  final iso = '${start.year}-${two(start.month)}-${two(start.day)}T${two(start.hour)}:${two(start.minute)}:00';
  return Notice(
    id: 'n1',
    category: '讲座宣讲类',
    title: '测试通知标题',
    publisher: 'Epiphany',
    content: '通知正文内容',
    timeText: '12月12日 19:00',
    startTime: iso,
    location: '星湖楼305报告厅',
    source: 'qq',
    confidence: 'high',
    status: Notice.statusPublished,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('未登录时展示登录页', (tester) async {
    final state = AppState(api: _FakeApi(), store: SessionStore());
    await state.bootstrap();
    await tester.pumpWidget(NoticeSyncApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('登录'), findsOneWidget);
    expect(find.text('还没有账号？注册'), findsOneWidget);
  });

  testWidgets('手机号格式错误时给出表单提示', (tester) async {
    final state = AppState(api: _FakeApi(), store: SessionStore());
    await state.bootstrap();
    await tester.pumpWidget(NoticeSyncApp(state: state));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '123');
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pumpAndSettle();

    expect(find.text('请输入正确的手机号'), findsOneWidget);
  });

  testWidgets('已登录时展示三视图与通知卡片', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'noticesync.token': 'token',
      'noticesync.user_id': 'u1',
      'noticesync.phone': '13800008000',
    });
    final api = _FakeApi(notices: <Notice>[_buildNotice()]);
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();
    await tester.pumpWidget(NoticeSyncApp(state: state));
    await tester.pumpAndSettle();

    expect(find.text('临期'), findsOneWidget);
    expect(find.text('时间线'), findsOneWidget);
    expect(find.text('全部'), findsOneWidget);
    expect(find.text('测试通知标题'), findsOneWidget);
    expect(find.text('未来 7 天 · 1 条'), findsOneWidget);
  });

  testWidgets('详情页展示动作按钮', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'noticesync.token': 'token',
      'noticesync.user_id': 'u1',
      'noticesync.phone': '13800008000',
    });
    final api = _FakeApi(notices: <Notice>[_buildNotice()]);
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();
    await tester.pumpWidget(NoticeSyncApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('测试通知标题'));
    await tester.pumpAndSettle();

    expect(find.text('通知详情'), findsOneWidget);
    expect(find.text('通知原文'), findsOneWidget);
    expect(find.text('加入日历'), findsOneWidget);
    expect(find.text('忽略'), findsOneWidget);
  });
}
