import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/models/calendar_subscription.dart';
import 'package:notice_app/services/api_client.dart';
import 'package:notice_app/services/session_store.dart';
import 'package:notice_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'noticesync.token': 'token',
      'noticesync.user_id': 'u1',
      'noticesync.phone': '13800008000',
    });
  });

  test('401 只处理一次：清会话并标记过期', () async {
    final api = FakeApi()..unauthorized = true;
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();

    expect(state.loggedIn, isFalse);
    expect(state.sessionExpired, isTrue);
    expect(state.consumeSessionExpired(), isTrue);
    expect(state.consumeSessionExpired(), isFalse);

    // 并发情况下第二次 401 不应再次触发清理或重复提示。
    await state.refreshNotices();
    expect(state.sessionExpired, isFalse);
  });

  test('绑定邮箱后持久化，解绑后清除', () async {
    final api = FakeApi();
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();

    final bound = await state.bindEmail(email: 'abc@qq.com', authCode: 'code123456');
    expect(bound, isTrue);
    expect(state.boundEmail, 'abc@qq.com');

    final snapshot = await SessionStore().load();
    expect(snapshot.boundEmail, 'abc@qq.com');

    final unbound = await state.unbindEmail();
    expect(unbound, isTrue);
    expect(state.boundEmail, isNull);
  });

  test('订阅接口失败时返回 null 并记录错误', () async {
    final api = FakeApi();
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();

    final subscription = await state.loadCalendarSubscription();
    expect(subscription, isNull);
    expect(state.error, isNotNull);
  });

  test('订阅成功时返回链接', () async {
    final api = FakeApi(
      subscription: const CalendarSubscription(
        url: 'http://1.2.3.4:3001/api/calendar/ics?token=abc',
        token: 'abc',
      ),
    );
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();

    final subscription = await state.loadCalendarSubscription();
    expect(subscription?.url, contains('token=abc'));
  });

  test('服务器地址缺省时使用部署地址，且自动补 http://', () async {
    final state = AppState(api: FakeApi(), store: SessionStore());
    await state.bootstrap();

    await state.updateBaseUrl('39.108.1.2:3001');
    expect(state.baseUrl, 'http://39.108.1.2:3001');

    await state.updateBaseUrl('https://notice.example.com/');
    expect(state.baseUrl, 'https://notice.example.com');
  });

  test('登录失败时不改变登录态', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final api = FakeApi()..failLogin = true;
    final state = AppState(api: api, store: SessionStore());
    await state.bootstrap();

    expect(state.loggedIn, isFalse);
    expect(await state.login('13800008000', '123456'), isFalse);
    expect(state.loggedIn, isFalse);
    expect(state.error, '手机号或密码错误');
  });

  test('ApiException 保留状态码', () {
    const error = ApiException('没有权限', statusCode: 403);
    expect(error.statusCode, 403);
    expect(error.toString(), '没有权限');
  });
}
