import 'package:shared_preferences/shared_preferences.dart';

/// 本地持久化的会话信息快照。
class SessionSnapshot {
  const SessionSnapshot({this.token, this.userId, this.phone, this.baseUrl, this.boundEmail});

  final String? token;
  final String? userId;
  final String? phone;
  final String? baseUrl;

  /// 本机记住的已绑定邮箱（后端暂无「查询绑定状态」接口，见 `app/README.md`）。
  final String? boundEmail;
}

/// 用 `shared_preferences` 保存 token、用户手机号、服务器地址与绑定邮箱。
///
/// 只保存登录态与少量账户配置，不缓存通知数据——通知必须实时从服务端拉取，
/// 避免出现「服务端已更新、App 仍显示旧数据」的问题。
class SessionStore {
  static const String _keyToken = 'noticesync.token';
  static const String _keyUserId = 'noticesync.user_id';
  static const String _keyPhone = 'noticesync.phone';
  static const String _keyBaseUrl = 'noticesync.base_url';
  static const String _keyEmail = 'noticesync.bound_email';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<SessionSnapshot> load() async {
    final prefs = await _prefs;
    return SessionSnapshot(
      token: prefs.getString(_keyToken),
      userId: prefs.getString(_keyUserId),
      phone: prefs.getString(_keyPhone),
      baseUrl: prefs.getString(_keyBaseUrl),
      boundEmail: prefs.getString(_keyEmail),
    );
  }

  Future<void> saveSession({required String token, required String userId, required String phone}) async {
    final prefs = await _prefs;
    await prefs.setString(_keyToken, token);
    await prefs.setString(_keyUserId, userId);
    await prefs.setString(_keyPhone, phone);
  }

  Future<void> clearSession() async {
    final prefs = await _prefs;
    await prefs.remove(_keyToken);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyPhone);
    await prefs.remove(_keyEmail);
  }

  Future<void> saveBaseUrl(String value) async {
    final prefs = await _prefs;
    await prefs.setString(_keyBaseUrl, value);
  }

  Future<void> saveBoundEmail(String email) async {
    final prefs = await _prefs;
    await prefs.setString(_keyEmail, email);
  }

  Future<void> clearBoundEmail() async {
    final prefs = await _prefs;
    await prefs.remove(_keyEmail);
  }
}
