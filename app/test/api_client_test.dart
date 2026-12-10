import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:notice_app/services/api_client.dart';

ApiClient clientReturning(http.Response Function(http.Request request) handler) {
  return ApiClient(
    baseUrl: 'http://127.0.0.1:3001',
    httpClient: MockClient((request) async => handler(request)),
  );
}

void main() {
  test('401 抛 UnauthorizedException', () async {
    final client = clientReturning(
      (_) => http.Response.bytes(
        utf8.encode('{"error":"未登录"}'),
        401,
        headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await expectLater(
      client.fetchNotices(),
      throwsA(
        isA<UnauthorizedException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having((error) => error.message, 'message', '未登录'),
      ),
    );
  });

  test('403 给出无权限提示', () async {
    final client = clientReturning((_) => http.Response('', 403));
    await expectLater(
      client.updateNotice('n1', <String, dynamic>{'status': 'published'}),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          contains('没有权限'),
        ),
      ),
    );
  });

  test('404 给出数据不存在提示', () async {
    final client = clientReturning((_) => http.Response('', 404));
    await expectLater(
      client.fetchNotice('missing'),
      throwsA(isA<ApiException>().having((error) => error.message, 'message', contains('不存在'))),
    );
  });

  test('订阅接口解析 url 与指引', () async {
    final client = clientReturning(
      (_) => http.Response(
        jsonEncode(<String, dynamic>{
          'url': 'http://1.2.3.4:3001/api/calendar/ics?token=t0k',
          'token': 't0k',
          'instructions': <String>['复制链接'],
        }),
        200,
        headers: <String, String>{'content-type': 'application/json'},
      ),
    );

    final subscription = await client.fetchCalendarSubscription();

    expect(subscription.url, contains('token=t0k'));
    expect(subscription.instructions, <String>['复制链接']);
  });

  test('订阅接口没有 url 时报错', () async {
    final client = clientReturning((_) => http.Response('{}', 200));
    await expectLater(client.fetchCalendarSubscription(), throwsA(isA<ApiException>()));
  });

  test('绑定邮箱按 snake_case 提交 auth_code', () async {
    late http.Request captured;
    final client = clientReturning((request) {
      captured = request;
      return http.Response('{"email":"abc@qq.com"}', 200);
    });

    final email = await client.bindEmail(email: 'abc@qq.com', authCode: 'code123456');

    expect(email, 'abc@qq.com');
    expect(captured.url.path, '/api/email/bind');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['email'], 'abc@qq.com');
    expect(body['auth_code'], 'code123456');
  });
}
