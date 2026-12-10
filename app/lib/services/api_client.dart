import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../app_config.dart';
import '../models/app_user.dart';
import '../models/bind_code.dart';
import '../models/calendar_subscription.dart';
import '../models/keyword_prefs.dart';
import '../models/notice.dart';
import '../models/notice_group.dart';
import '../models/parsed_draft.dart';

/// 接口调用失败时抛出的异常，`message` 可直接展示给用户。
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// 401：token 失效或过期，调用方应清空会话并回到登录页。
class UnauthorizedException extends ApiException {
  const UnauthorizedException([super.message = '登录已过期，请重新登录'])
    : super(statusCode: 401);
}

/// 主动上传的结果：`duplicated == true` 表示后端命中去重规则，
/// 返回的是已有记录（见 `server.js` 的 `POST /api/notices`）。
class NoticeCreateResult {
  const NoticeCreateResult({required this.notice, this.duplicated = false});

  final Notice notice;
  final bool duplicated;
}

/// 客户端依赖的全部后端接口。
///
/// 这份接口严格对应 `项目计划.md`「接口约定」与 `工作日志.md`「接口规范」，
/// 客户端不直连数据库、不写任何服务端逻辑（见 `开发规范.md` 第二节）。
abstract class NoticeApi {
  String get baseUrl;

  set baseUrl(String value);

  String? get token;

  set token(String? value);

  Future<AuthResult> login(String phone, String password);

  Future<AppUser> register(String phone, String password);

  Future<List<Notice>> fetchNotices({String? status, String? category, String? keyword});

  Future<List<Notice>> fetchPending();

  Future<Notice> fetchNotice(String id);

  Future<Notice> updateNotice(String id, Map<String, dynamic> patch);

  Future<void> deleteNotice(String id);

  /// `GET /api/notices/{id}/raw`，回看原文。
  Future<String> fetchRawText(String id);

  /// `POST /api/parse`，返回 null 表示后端判定为非通知。
  Future<ParsedDraft?> parseText(String text, {String publisher = ''});

  Future<NoticeCreateResult> createNotice(Map<String, dynamic> payload);

  Future<List<NoticeGroup>> fetchGroups();

  Future<List<NoticeGroup>> fetchMyGroups();

  /// `PUT /api/groups/{group_id}/enabled`：切换该群的采集开关。
  Future<NoticeGroup> setGroupEnabled(String groupId, bool enabled);

  /// `PUT /api/groups/{group_id}`：给群设置备注名。
  Future<NoticeGroup> renameGroup(String groupId, String name);

  /// `DELETE /api/groups/{group_id}`：删除机器人已加入的群。
  Future<void> deleteGroup(String groupId);

  /// `DELETE /api/groups/{group_id}/mine`：解绑当前用户与该群。
  Future<void> unbindGroup(String groupId);

  /// `GET /api/preferences`：读取收集偏好。
  Future<KeywordPrefs> fetchPreferences();

  /// `PUT /api/preferences`：保存收集偏好。
  Future<KeywordPrefs> updatePreferences(KeywordPrefs prefs);

  Future<BindCode> requestBindCode({String groupId = ''});

  /// `GET /api/calendar/subscribe`：订阅 URL（含私有 token）与添加指引。
  Future<CalendarSubscription> fetchCalendarSubscription();

  /// `POST /api/email/bind`：绑定 QQ 邮箱（邮箱地址 + 授权码）。
  Future<String> bindEmail({required String email, required String authCode});

  /// `DELETE /api/email/unbind`：解除邮箱绑定。
  Future<void> unbindEmail({String email = ''});
}

/// 基于 `package:http` 的实现，零状态耦合，便于测试时替换。
class ApiClient implements NoticeApi {
  ApiClient({String baseUrl = AppConfig.defaultApiBaseUrl, http.Client? httpClient, this.timeout = AppConfig.requestTimeout})
    : _baseUrl = normalizeBaseUrl(baseUrl),
      _http = httpClient ?? http.Client();

  final http.Client _http;
  final Duration timeout;

  String _baseUrl;
  String? _token;

  @override
  String get baseUrl => _baseUrl;

  @override
  set baseUrl(String value) => _baseUrl = normalizeBaseUrl(value);

  @override
  String? get token => _token;

  @override
  set token(String? value) => _token = value;

  /// 去掉末尾斜杠，并补全 `http://`，避免用户只填 `192.168.1.10:3001`。
  static String normalizeBaseUrl(String value) {
    var text = value.trim();
    if (text.isEmpty) return AppConfig.defaultApiBaseUrl;
    if (!text.startsWith('http://') && !text.startsWith('https://')) {
      text = 'http://$text';
    }
    while (text.endsWith('/')) {
      text = text.substring(0, text.length - 1);
    }
    return text;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = Uri.parse('$_baseUrl$path');
    if (query == null || query.isEmpty) return base;
    final effective = <String, String>{};
    query.forEach((key, value) {
      if (value.isNotEmpty) effective[key] = value;
    });
    if (effective.isEmpty) return base;
    return base.replace(queryParameters: effective);
  }

  Map<String, String> _headers() => <String, String>{
    'Accept': 'application/json',
    'Content-Type': 'application/json; charset=utf-8',
    if (_token != null && _token!.isNotEmpty) 'Authorization': 'Bearer $_token',
  };

  Future<http.Response> _dispatch(String method, Uri uri, Object? body) async {
    final headers = _headers();
    final encoded = body == null ? null : jsonEncode(body);
    try {
      final future = switch (method) {
        'GET' => _http.get(uri, headers: headers),
        'POST' => _http.post(uri, headers: headers, body: encoded),
        'PUT' => _http.put(uri, headers: headers, body: encoded),
        'DELETE' => _http.delete(uri, headers: headers),
        _ => throw ApiException('不支持的请求方法 $method'),
      };
      return await future.timeout(timeout);
    } on TimeoutException {
      throw const ApiException('请求超时，请检查服务器地址与网络');
    } on ApiException {
      rethrow;
    } on FormatException {
      throw const ApiException('服务器地址格式不正确');
    } catch (error) {
      throw ApiException('无法连接服务器（$error）');
    }
  }

  Future<dynamic> _request(String method, String path, {Map<String, String>? query, Object? body}) async {
    final response = await _dispatch(method, _uri(path, query), body);
    final text = response.bodyBytes.isEmpty ? '' : utf8.decode(response.bodyBytes, allowMalformed: true);
    dynamic decoded;
    if (text.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        decoded = null;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    final serverMessage = _errorMessage(decoded);
    switch (response.statusCode) {
      case 401:
        throw UnauthorizedException(serverMessage ?? '登录已过期，请重新登录');
      case 403:
        throw ApiException(
          serverMessage ?? '没有权限操作该数据（可能不属于当前账号）',
          statusCode: 403,
        );
      case 404:
        throw ApiException(serverMessage ?? '数据不存在或已被删除', statusCode: 404);
    }
    throw ApiException(serverMessage ?? '请求失败（HTTP ${response.statusCode}）', statusCode: response.statusCode);
  }

  String? _errorMessage(dynamic decoded) {
    if (decoded is Map && decoded['error'] != null) {
      return decoded['error'].toString();
    }
    return null;
  }

  List<Notice> _noticeList(dynamic decoded) {
    if (decoded is Map && decoded['notices'] is List) {
      return (decoded['notices'] as List)
          .whereType<Map<String, dynamic>>()
          .map(Notice.fromJson)
          .toList(growable: false);
    }
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().map(Notice.fromJson).toList(growable: false);
    }
    return const <Notice>[];
  }

  List<NoticeGroup> _groupList(dynamic decoded) {
    if (decoded is Map && decoded['groups'] is List) {
      return (decoded['groups'] as List)
          .whereType<Map<String, dynamic>>()
          .map(NoticeGroup.fromJson)
          .toList(growable: false);
    }
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().map(NoticeGroup.fromJson).toList(growable: false);
    }
    return const <NoticeGroup>[];
  }

  @override
  Future<AuthResult> login(String phone, String password) async {
    final decoded = await _request('POST', '/api/auth/login', body: <String, dynamic>{
      'phone': phone.trim(),
      'password': password,
    });
    if (decoded is! Map) throw const ApiException('登录响应格式不正确');
    final token = (decoded['token'] ?? '').toString();
    final userJson = decoded['user'];
    if (token.isEmpty || userJson is! Map<String, dynamic>) {
      throw const ApiException('登录响应缺少 token 或用户信息');
    }
    _token = token;
    return AuthResult(token: token, user: AppUser.fromJson(userJson));
  }

  @override
  Future<AppUser> register(String phone, String password) async {
    final decoded = await _request('POST', '/api/auth/register', body: <String, dynamic>{
      'phone': phone.trim(),
      'password': password,
    });
    if (decoded is! Map) throw const ApiException('注册响应格式不正确');
    final userJson = decoded['user'];
    final raw = userJson is Map<String, dynamic>
        ? userJson
        : <String, dynamic>{'id': decoded['id'], 'phone': decoded['phone']};
    return AppUser.fromJson(raw);
  }

  @override
  Future<List<Notice>> fetchNotices({String? status, String? category, String? keyword}) async {
    final query = <String, String>{};
    if (status != null && status.isNotEmpty) query['status'] = status;
    if (category != null && category.isNotEmpty) query['category'] = category;
    if (keyword != null && keyword.isNotEmpty) query['keyword'] = keyword;
    final decoded = await _request('GET', '/api/notices', query: query);
    return _noticeList(decoded);
  }

  @override
  Future<List<Notice>> fetchPending() async {
    final decoded = await _request('GET', '/api/pending');
    return _noticeList(decoded);
  }

  @override
  Future<Notice> fetchNotice(String id) async {
    final decoded = await _request('GET', '/api/notices/${Uri.encodeComponent(id)}');
    if (decoded is! Map<String, dynamic>) throw const ApiException('通知详情格式不正确');
    return Notice.fromJson(decoded);
  }

  @override
  Future<Notice> updateNotice(String id, Map<String, dynamic> patch) async {
    final decoded = await _request(
      'PUT',
      '/api/notices/${Uri.encodeComponent(id)}',
      body: patch,
    );
    if (decoded is! Map<String, dynamic>) throw const ApiException('更新结果格式不正确');
    return Notice.fromJson(decoded);
  }

  @override
  Future<void> deleteNotice(String id) async {
    await _request('DELETE', '/api/notices/${Uri.encodeComponent(id)}');
  }

  @override
  Future<String> fetchRawText(String id) async {
    final decoded = await _request('GET', '/api/notices/${Uri.encodeComponent(id)}/raw');
    if (decoded is Map && decoded['raw'] != null) return decoded['raw'].toString();
    return '';
  }

  @override
  Future<ParsedDraft?> parseText(String text, {String publisher = ''}) async {
    final decoded = await _request('POST', '/api/parse', body: <String, dynamic>{
      'text': text,
      'publisher': publisher,
    });
    if (decoded is! Map) throw const ApiException('解析响应格式不正确');
    final parsed = decoded['parsed'];
    if (parsed is! Map<String, dynamic>) return null;
    return ParsedDraft.fromJson(parsed);
  }

  @override
  Future<NoticeCreateResult> createNotice(Map<String, dynamic> payload) async {
    final decoded = await _request('POST', '/api/notices', body: payload);
    if (decoded is Map && decoded['notice'] is Map<String, dynamic>) {
      return NoticeCreateResult(
        notice: Notice.fromJson(decoded['notice'] as Map<String, dynamic>),
        duplicated: decoded['duplicated'] == true,
      );
    }
    if (decoded is Map<String, dynamic>) {
      return NoticeCreateResult(notice: Notice.fromJson(decoded));
    }
    throw const ApiException('入库响应格式不正确');
  }

  @override
  Future<List<NoticeGroup>> fetchGroups() async {
    final decoded = await _request('GET', '/api/groups');
    return _groupList(decoded);
  }

  @override
  Future<List<NoticeGroup>> fetchMyGroups() async {
    final decoded = await _request('GET', '/api/groups/mine');
    return _groupList(decoded);
  }

  @override
  Future<NoticeGroup> setGroupEnabled(String groupId, bool enabled) async {
    final decoded = await _request(
      'PUT',
      '/api/groups/${Uri.encodeComponent(groupId)}/enabled',
      body: <String, dynamic>{'enabled': enabled},
    );
    if (decoded is! Map<String, dynamic>) throw const ApiException('群开关响应格式不正确');
    return NoticeGroup.fromJson(decoded);
  }

  @override
  Future<NoticeGroup> renameGroup(String groupId, String name) async {
    final decoded = await _request(
      'PUT',
      '/api/groups/${Uri.encodeComponent(groupId)}',
      body: <String, dynamic>{'name': name},
    );
    if (decoded is! Map<String, dynamic>) throw const ApiException('群名响应格式不正确');
    return NoticeGroup.fromJson(decoded);
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    await _request('DELETE', '/api/groups/${Uri.encodeComponent(groupId)}');
  }

  @override
  Future<void> unbindGroup(String groupId) async {
    await _request('DELETE', '/api/groups/${Uri.encodeComponent(groupId)}/mine');
  }

  @override
  Future<KeywordPrefs> fetchPreferences() async {
    final decoded = await _request('GET', '/api/preferences');
    if (decoded is! Map<String, dynamic>) throw const ApiException('偏好响应格式不正确');
    return KeywordPrefs.fromJson(decoded);
  }

  @override
  Future<KeywordPrefs> updatePreferences(KeywordPrefs prefs) async {
    final decoded = await _request('PUT', '/api/preferences', body: prefs.toJson());
    if (decoded is! Map<String, dynamic>) throw const ApiException('偏好响应格式不正确');
    return KeywordPrefs.fromJson(decoded);
  }

  @override
  Future<BindCode> requestBindCode({String groupId = ''}) async {
    final decoded = await _request('POST', '/api/groups/bind', body: <String, dynamic>{
      if (groupId.trim().isNotEmpty) 'group_id': groupId.trim(),
    });
    if (decoded is! Map<String, dynamic>) throw const ApiException('绑定码响应格式不正确');
    return BindCode.fromJson(decoded);
  }

  @override
  Future<CalendarSubscription> fetchCalendarSubscription() async {
    final decoded = await _request('GET', '/api/calendar/subscribe');
    if (decoded is! Map<String, dynamic>) throw const ApiException('订阅响应格式不正确');
    final subscription = CalendarSubscription.fromJson(decoded);
    if (subscription.url.isEmpty) throw const ApiException('服务器未返回订阅链接');
    return subscription;
  }

  @override
  Future<String> bindEmail({required String email, required String authCode}) async {
    final decoded = await _request('POST', '/api/email/bind', body: <String, dynamic>{
      'email': email.trim(),
      'auth_code': authCode.trim(),
    });
    final fallback = email.trim();
    if (decoded is Map && decoded['email'] != null) {
      final value = decoded['email'].toString().trim();
      return value.isEmpty ? fallback : value;
    }
    return fallback;
  }

  @override
  Future<void> unbindEmail({String email = ''}) async {
    await _request(
      'DELETE',
      '/api/email/unbind',
      body: email.trim().isEmpty ? null : <String, dynamic>{'email': email.trim()},
    );
  }
}
