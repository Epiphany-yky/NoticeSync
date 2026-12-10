/// 登录用户（`POST /api/auth/login` 返回的 `user` 字段）。
class AppUser {
  const AppUser({required this.id, required this.phone});

  final String id;
  final String phone;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: (json['id'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
    );
  }

  /// `138****8000` 形式的脱敏展示。
  String get maskedPhone {
    final value = phone.trim();
    if (value.length < 7) return value;
    return '${value.substring(0, 3)}****${value.substring(value.length - 4)}';
  }
}

/// 登录结果：服务端返回的 token 与用户信息。
class AuthResult {
  const AuthResult({required this.token, required this.user});

  final String token;
  final AppUser user;
}
