import 'package:flutter/foundation.dart';

import '../app_config.dart';
import '../models/app_user.dart';
import '../models/bind_code.dart';
import '../models/notice.dart';
import '../models/notice_group.dart';
import '../models/parsed_draft.dart';
import '../services/api_client.dart';
import '../services/session_store.dart';

/// 客户端全局状态：登录态、通知列表、待确认列表、群列表。
///
/// 状态变化统一经 [ChangeNotifier] 通知界面刷新；
/// 所有网络错误收敛到 [error]，由页面用 SnackBar 提示。
class AppState extends ChangeNotifier {
  AppState({required this.api, required this.store});

  final NoticeApi api;
  final SessionStore store;

  bool _booting = true;
  bool _loadingNotices = false;
  bool _loadingPending = false;
  bool _loadingGroups = false;
  AppUser? _user;
  String _baseUrl = AppConfig.defaultApiBaseUrl;
  String? _error;
  List<Notice> _notices = const <Notice>[];
  List<Notice> _pending = const <Notice>[];
  List<NoticeGroup> _groups = const <NoticeGroup>[];
  List<NoticeGroup> _myGroups = const <NoticeGroup>[];

  bool get booting => _booting;

  bool get loadingNotices => _loadingNotices;

  bool get loadingPending => _loadingPending;

  bool get loadingGroups => _loadingGroups;

  bool get loggedIn => _user != null;

  AppUser? get user => _user;

  String get baseUrl => _baseUrl;

  String? get error => _error;

  List<Notice> get notices => List<Notice>.unmodifiable(_notices);

  List<Notice> get pending => List<Notice>.unmodifiable(_pending);

  List<NoticeGroup> get groups => List<NoticeGroup>.unmodifiable(_groups);

  List<NoticeGroup> get myGroups => List<NoticeGroup>.unmodifiable(_myGroups);

  /// 应用启动：恢复服务器地址与登录态，然后拉取数据。
  Future<void> bootstrap() async {
    final snapshot = await store.load();
    _baseUrl = ApiClient.normalizeBaseUrl(snapshot.baseUrl ?? AppConfig.defaultApiBaseUrl);
    api.baseUrl = _baseUrl;
    final token = snapshot.token;
    if (token != null && token.isNotEmpty) {
      api.token = token;
      _user = AppUser(id: snapshot.userId ?? '', phone: snapshot.phone ?? '');
    }
    _booting = false;
    notifyListeners();
    if (_user != null) {
      await refreshAll();
    }
  }

  Future<bool> login(String phone, String password) async {
    final result = await _run<AuthResult>(() => api.login(phone, password));
    if (result == null) return false;
    api.token = result.token;
    _user = result.user;
    await store.saveSession(token: result.token, userId: result.user.id, phone: result.user.phone);
    notifyListeners();
    await refreshAll();
    return true;
  }

  Future<bool> register(String phone, String password) async {
    final created = await _run<AppUser>(() => api.register(phone, password));
    if (created == null) return false;
    return login(phone, password);
  }

  Future<void> logout() async {
    api.token = null;
    _user = null;
    _notices = const <Notice>[];
    _pending = const <Notice>[];
    _groups = const <NoticeGroup>[];
    _myGroups = const <NoticeGroup>[];
    _error = null;
    await store.clearSession();
    notifyListeners();
  }

  /// 修改服务器地址：持久化后立刻重新拉取（未登录时只保存）。
  Future<void> updateBaseUrl(String value) async {
    _baseUrl = ApiClient.normalizeBaseUrl(value);
    api.baseUrl = _baseUrl;
    await store.saveBaseUrl(_baseUrl);
    notifyListeners();
    if (_user != null) {
      await refreshAll();
    }
  }

  Future<void> refreshAll() async {
    await Future.wait(<Future<void>>[refreshNotices(), refreshPending(), refreshGroups()]);
  }

  Future<void> refreshNotices() async {
    _loadingNotices = true;
    notifyListeners();
    try {
      _notices = await api.fetchNotices();
      _error = null;
    } on ApiException catch (error) {
      _error = error.message;
    } catch (error) {
      _error = '加载通知失败：$error';
    } finally {
      _loadingNotices = false;
      notifyListeners();
    }
  }

  Future<void> refreshPending() async {
    _loadingPending = true;
    notifyListeners();
    try {
      _pending = await api.fetchPending();
      _error = null;
    } on ApiException catch (error) {
      _error = error.message;
    } catch (error) {
      _error = '加载待确认列表失败：$error';
    } finally {
      _loadingPending = false;
      notifyListeners();
    }
  }

  Future<void> refreshGroups() async {
    if (_user == null) return;
    _loadingGroups = true;
    notifyListeners();
    try {
      final results = await Future.wait(<Future<List<NoticeGroup>>>[
        api.fetchGroups(),
        api.fetchMyGroups(),
      ]);
      _groups = results[0];
      _myGroups = results[1];
      _error = null;
    } on ApiException catch (error) {
      _error = error.message;
    } catch (error) {
      _error = '加载群列表失败：$error';
    } finally {
      _loadingGroups = false;
      notifyListeners();
    }
  }

  /// 状态流转：pending → published / discarded，published → discarded。
  Future<bool> setStatus(Notice notice, String status) async {
    final updated = await _run<Notice>(() => api.updateNotice(notice.id, <String, dynamic>{'status': status}));
    if (updated == null) return false;
    _replace(_notices, updated);
    _replace(_pending, updated);
    notifyListeners();
    return true;
  }

  Future<bool> patchNotice(Notice notice, Map<String, dynamic> patch) async {
    final updated = await _run<Notice>(() => api.updateNotice(notice.id, patch));
    if (updated == null) return false;
    _replace(_notices, updated);
    _replace(_pending, updated);
    notifyListeners();
    return true;
  }

  Future<bool> deleteNotice(String id) async {
    final done = await _run<bool>(() async {
      await api.deleteNotice(id);
      return true;
    });
    if (done != true) return false;
    _notices = _notices.where((notice) => notice.id != id).toList(growable: false);
    _pending = _pending.where((notice) => notice.id != id).toList(growable: false);
    notifyListeners();
    return true;
  }

  Future<NoticeCreateResult?> createNotice(Map<String, dynamic> payload) async {
    final result = await _run<NoticeCreateResult>(() => api.createNotice(payload));
    if (result == null) return null;
    final existing = _notices.indexWhere((notice) => notice.id == result.notice.id);
    if (existing >= 0) {
      _notices = List<Notice>.of(_notices)..[existing] = result.notice;
    } else {
      _notices = <Notice>[result.notice, ..._notices];
    }
    if (result.notice.isPending) {
      _pending = <Notice>[result.notice, ..._pending.where((notice) => notice.id != result.notice.id)];
    } else {
      _pending = _pending.where((notice) => notice.id != result.notice.id).toList(growable: false);
    }
    notifyListeners();
    return result;
  }

  Future<ParsedDraft?> parseText(String text, {String publisher = ''}) {
    return _run<ParsedDraft?>(() async {
      final parsed = await api.parseText(text, publisher: publisher);
      return parsed;
    });
  }

  Future<BindCode?> requestBindCode(String groupId) {
    return _run<BindCode>(() => api.requestBindCode(groupId));
  }

  /// 回看原文：优先取 `/raw`，失败时退回通知正文。
  Future<String> loadRawText(Notice notice) async {
    try {
      final raw = await api.fetchRawText(notice.id);
      if (raw.trim().isNotEmpty) return raw;
    } on ApiException {
      // 原文接口不可用时退回 content，不打断阅读。
    }
    return notice.content;
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void _replace(List<Notice> source, Notice updated) {
    final index = source.indexWhere((notice) => notice.id == updated.id);
    if (index >= 0) {
      source[index] = updated;
    }
  }

  /// 统一异常收敛：成功返回结果，失败记录 [error] 并返回 null。
  Future<T?> _run<T>(Future<T> Function() action) async {
    _error = null;
    try {
      return await action();
    } on ApiException catch (error) {
      _error = error.message;
    } catch (error) {
      _error = '操作失败：$error';
    }
    notifyListeners();
    return null;
  }
}
