import 'package:shared_preferences/shared_preferences.dart';

/// 本地持久化的会话信息快照。
class SessionSnapshot {
  const SessionSnapshot({this.token, this.userId, this.phone, this.baseUrl});

  final String? token;
  final String? userId;
  final String? phone;
  final String? baseUrl;
}

/// 用 `shared_preferences` 保存 token、用户手机号与服务器地址。
///
/// 只保存登录态，不缓存通知数据——通知必须实时从服务端拉取，
/// 避免出现「服务端已更新、App 仍显示旧数据」的问题。
class SessionStore {
  static const String _keyToken = 'noticesync.token';
  static const String _keyUserId = 'noticesync.user_id';
  static const String _keyPhone = 'noticesync.phone';
  static const String _keyBaseUrl = 'noticesync.base_url';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<SessionSnapshot> load() async {
    final prefs = await _prefs;
    return SessionSnapshot(
      token: prefs.getString(_keyToken),
      userId: prefs.getString(_keyUserId),
      phone: prefs.getString(_keyPhone),
      baseUrl: prefs.getString(_keyBaseUrl),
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
  }

  Future<void> saveBaseUrl(String value) async {
    final prefs = await _prefs;
    await prefs.setString(_keyBaseUrl, value);
  }
}
