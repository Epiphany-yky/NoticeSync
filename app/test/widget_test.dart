import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/main.dart';
import 'package:notice_app/models/notice.dart';
import 'package:notice_app/models/notice_group.dart';
import 'package:notice_app/screens/email_bind_screen.dart';
import 'package:notice_app/services/session_store.dart';
import 'package:notice_app/state/app_scope.dart';
import 'package:notice_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

Notice buildNotice({String status = Notice.statusPublished}) {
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
    status: status,
  );
}

AppState buildState(FakeApi api) => AppState(api: api, store: SessionStore());

Future<void> pumpApp(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(NoticeSyncApp(state: state));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('未登录时展示登录页', (tester) async {
    final state = buildState(FakeApi());
    await state.bootstrap();
    await pumpApp(tester, state);

    expect(find.text('登录'), findsOneWidget);
    expect(find.text('还没有账号？注册'), findsOneWidget);
  });

  testWidgets('手机号格式错误时给出表单提示', (tester) async {
    final state = buildState(FakeApi());
    await state.bootstrap();
    await pumpApp(tester, state);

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
    final api = FakeApi(notices: <Notice>[buildNotice()]);
    final state = buildState(api);
    await state.bootstrap();
    await pumpApp(tester, state);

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
    final state = buildState(FakeApi(notices: <Notice>[buildNotice()]));
    await state.bootstrap();
    await pumpApp(tester, state);

    await tester.tap(find.text('测试通知标题'));
    await tester.pumpAndSettle();

    expect(find.text('通知详情'), findsOneWidget);
    expect(find.text('通知原文'), findsOneWidget);
    expect(find.text('加入日历'), findsOneWidget);
    expect(find.text('忽略'), findsOneWidget);
  });

  testWidgets('接口返回 401 时自动回登录页并提示一次', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'noticesync.token': 'expired',
      'noticesync.user_id': 'u1',
      'noticesync.phone': '13800008000',
    });
    final api = FakeApi()..unauthorized = true;
    final state = buildState(api);
    await state.bootstrap();

    expect(state.loggedIn, isFalse);
    expect(state.sessionExpired, isTrue);

    await pumpApp(tester, state);

    expect(find.text('登录'), findsOneWidget);
    expect(find.text('登录已过期，请重新登录'), findsOneWidget);
  });

  testWidgets('邮箱绑定页：提交邮箱与授权码后显示已绑定', (tester) async {
    final api = FakeApi(groups: const <NoticeGroup>[]);
    final state = buildState(api);
    await state.bootstrap();
    await tester.pumpWidget(
      AppScope(
        state: state,
        child: const MaterialApp(home: EmailBindScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('QQ 邮箱地址'), findsOneWidget);
    expect(find.text('如何生成授权码'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'QQ 邮箱地址'), 'abc@qq.com');
    await tester.enterText(find.widgetWithText(TextFormField, '邮箱授权码'), 'abcdefgh12345678');
    await tester.tap(find.widgetWithText(FilledButton, '绑定邮箱'));
    await tester.pumpAndSettle();

    expect(state.boundEmail, 'abc@qq.com');
    expect(find.text('已绑定的邮箱'), findsOneWidget);
    expect(find.text('abc@qq.com'), findsAtLeastNWidgets(1));
    expect(find.text('解绑'), findsOneWidget);
  });
}
