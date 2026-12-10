/// `POST /api/groups/bind` 返回的 6 位绑定码，10 分钟内有效。
///
/// 流程见 `项目计划.md`「选群与群绑定」：App 生成绑定码 →
/// 用户在该群发 `@机器人 绑定 123456` → 服务器校验后写入 `user_groups`。
class BindCode {
  const BindCode({required this.code, required this.expiresAt});

  final String code;

  /// 绑定码过期时间（本地时间）。
  final DateTime expiresAt;

  factory BindCode.fromJson(Map<String, dynamic> json) {
    final rawExpire = json['expires_at'];
    final millis = rawExpire is num
        ? rawExpire.toInt()
        : int.tryParse((rawExpire ?? '').toString()) ?? 0;
    return BindCode(
      code: (json['code'] ?? '').toString(),
      expiresAt: millis > 0
          ? DateTime.fromMillisecondsSinceEpoch(millis)
          : DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  /// 剩余有效期，已过期返回 [Duration.zero]。
  Duration remaining({DateTime? now}) {
    final left = expiresAt.difference(now ?? DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// `09:12` 形式的倒计时。
  String get countdownLabel {
    final left = remaining();
    final minutes = left.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = left.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
