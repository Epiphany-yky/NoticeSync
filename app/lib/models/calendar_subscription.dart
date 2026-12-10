/// `GET /api/calendar/subscribe` 返回的订阅信息。
///
/// 结构见 `需求与分工.md` 第五节与 `修改要求.md` 3.3：
/// 后端返回一条长期有效的订阅 URL（含私有 token），
/// 用户把它粘贴进系统日历的「从链接订阅」即可自动更新。
class CalendarSubscription {
  const CalendarSubscription({
    required this.url,
    this.token = '',
    this.instructions = const <String>[],
  });

  final String url;
  final String token;
  final List<String> instructions;

  bool get isHttps => url.startsWith('https://');

  /// 隐藏链接中的 token，用于日志或截图场景。
  String get maskedUrl {
    final value = token.trim();
    if (value.isEmpty) return url;
    return url.replaceAll(value, '******');
  }

  /// 容错解析：后端字段名可能是 url / subscribe_url / ics_url，指引可能是
  /// 字符串数组或一整段文字。
  factory CalendarSubscription.fromJson(Map<String, dynamic> json) {
    String read(List<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString().trim();
        }
      }
      return '';
    }

    final url = read(<String>['url', 'subscribe_url', 'subscribeUrl', 'ics_url', 'icsUrl']);
    final token = read(<String>['token', 'access_token']);
    final rawInstructions = json['instructions'] ?? json['guide'] ?? json['steps'];
    final instructions = <String>[];
    if (rawInstructions is List) {
      for (final item in rawInstructions) {
        final text = item?.toString().trim() ?? '';
        if (text.isNotEmpty) instructions.add(text);
      }
    } else if (rawInstructions != null) {
      final text = rawInstructions.toString().trim();
      if (text.isNotEmpty) {
        instructions.addAll(
          text.split(RegExp(r'\r?\n')).map((line) => line.trim()).where((line) => line.isNotEmpty),
        );
      }
    }
    return CalendarSubscription(url: url, token: token, instructions: instructions);
  }
}
