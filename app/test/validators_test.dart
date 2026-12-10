import 'package:flutter_test/flutter_test.dart';
import 'package:notice_app/models/calendar_subscription.dart';
import 'package:notice_app/utils/validators.dart';

void main() {
  group('邮箱与授权码校验', () {
    test('合法邮箱通过', () {
      expect(validateEmail('abc@qq.com'), isNull);
      expect(validateEmail('a.b+c@stu.whu.edu.cn'), isNull);
    });

    test('非法邮箱给出提示', () {
      expect(validateEmail(''), '请填写邮箱地址');
      expect(validateEmail('abc'), '邮箱格式不正确');
      expect(validateEmail('abc@qq'), '邮箱格式不正确');
    });

    test('授权码空值与过短拦截', () {
      expect(validateAuthCode(''), '请填写授权码');
      expect(validateAuthCode('123'), '授权码不完整，请重新复制');
      expect(validateAuthCode('abcdefgh12345678'), isNull);
    });

    test('手机号与密码规则与后端一致', () {
      expect(validatePhone('13800008000'), isNull);
      expect(validatePhone('12345'), '请输入正确的手机号');
      expect(validatePassword('123'), '密码至少 6 位');
      expect(validatePassword('123456'), isNull);
    });
  });

  group('订阅信息解析', () {
    test('标准字段', () {
      final subscription = CalendarSubscription.fromJson(<String, dynamic>{
        'url': 'http://1.2.3.4:3001/api/calendar/ics?token=abc',
        'token': 'abc',
        'instructions': <String>['复制链接', '系统日历订阅'],
      });

      expect(subscription.url, contains('token=abc'));
      expect(subscription.token, 'abc');
      expect(subscription.instructions.length, 2);
    });

    test('兼容 subscribe_url 与整段指引文本', () {
      final subscription = CalendarSubscription.fromJson(<String, dynamic>{
        'subscribe_url': 'http://1.2.3.4:3001/api/calendar/ics?token=xyz',
        'guide': '第一步\n第二步',
      });

      expect(subscription.url, endsWith('token=xyz'));
      expect(subscription.instructions, <String>['第一步', '第二步']);
    });

    test('缺字段时不抛异常，url 为空由调用方判定', () {
      final subscription = CalendarSubscription.fromJson(<String, dynamic>{});
      expect(subscription.url, '');
      expect(subscription.instructions, isEmpty);
    });

    test('maskedUrl 隐藏 token', () {
      const subscription = CalendarSubscription(
        url: 'http://1.2.3.4:3001/api/calendar/ics?token=secret',
        token: 'secret',
      );
      expect(subscription.maskedUrl, contains('******'));
      expect(subscription.maskedUrl, isNot(contains('secret')));
    });
  });
}
