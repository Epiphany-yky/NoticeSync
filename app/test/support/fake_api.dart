import 'package:notice_app/models/app_user.dart';
import 'package:notice_app/models/bind_code.dart';
import 'package:notice_app/models/calendar_subscription.dart';
import 'package:notice_app/models/keyword_prefs.dart';
import 'package:notice_app/models/notice.dart';
import 'package:notice_app/models/notice_group.dart';
import 'package:notice_app/models/parsed_draft.dart';
import 'package:notice_app/services/api_client.dart';

/// 用内存数据替代真实 HTTP，保证测试不依赖后端。
class FakeApi implements NoticeApi {
  FakeApi({
    List<Notice>? notices,
    List<NoticeGroup>? groups,
    List<NoticeGroup>? myGroups,
    this.subscription,
  }) : notices = notices ?? <Notice>[],
       groups = groups ?? <NoticeGroup>[],
       myGroups = myGroups ?? <NoticeGroup>[];

  List<Notice> notices;
  List<NoticeGroup> groups;
  List<NoticeGroup> myGroups;
  CalendarSubscription? subscription;

  /// 设为 true 后所有业务接口都抛 401，用于验证自动重新登录。
  bool unauthorized = false;

  /// 设为 true 后登录接口返回「手机号或密码错误」。
  bool failLogin = false;

  String boundEmail = '';
  int loginCount = 0;
  List<String> collectKeywords = <String>[];
  List<String> filterKeywords = <String>[];

  @override
  String baseUrl = 'http://127.0.0.1:3001';

  @override
  String? token;

  void _guard() {
    if (unauthorized) throw const UnauthorizedException();
  }

  @override
  Future<AuthResult> login(String phone, String password) async {
    loginCount++;
    if (failLogin) throw const ApiException('手机号或密码错误');
    token = 'fake-token';
    return AuthResult(token: 'fake-token', user: AppUser(id: 'u1', phone: phone));
  }

  @override
  Future<AppUser> register(String phone, String password) async {
    return AppUser(id: 'u1', phone: phone);
  }

  @override
  Future<List<Notice>> fetchNotices({String? status, String? category, String? keyword}) async {
    _guard();
    return notices;
  }

  @override
  Future<List<Notice>> fetchPending() async {
    _guard();
    final source = notices.where((notice) => notice.isPending).toList();
    return source;
  }

  @override
  Future<Notice> fetchNotice(String id) async {
    _guard();
    return notices.firstWhere((notice) => notice.id == id);
  }

  @override
  Future<Notice> updateNotice(String id, Map<String, dynamic> patch) async {
    _guard();
    final index = notices.indexWhere((notice) => notice.id == id);
    final updated = notices[index].copyWith(status: patch['status'] as String?);
    notices[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteNotice(String id) async {
    _guard();
    notices = notices.where((notice) => notice.id != id).toList();
  }

  @override
  Future<String> fetchRawText(String id) async {
    _guard();
    return notices.firstWhere((notice) => notice.id == id).content;
  }

  @override
  Future<ParsedDraft?> parseText(String text, {String publisher = ''}) async {
    _guard();
    return const ParsedDraft(title: '识别出的标题', category: '讲座宣讲类', confidence: 'high');
  }

  @override
  Future<NoticeCreateResult> createNotice(Map<String, dynamic> payload) async {
    _guard();
    final created = Notice(
      id: 'new',
      category: (payload['category'] ?? '').toString(),
      title: (payload['title'] ?? '').toString(),
      content: (payload['content'] ?? '').toString(),
      status: Notice.statusPublished,
      source: 'upload',
    );
    notices = <Notice>[created, ...notices];
    return NoticeCreateResult(notice: created);
  }

  @override
  Future<List<NoticeGroup>> fetchGroups() async {
    _guard();
    return groups;
  }

  @override
  Future<List<NoticeGroup>> fetchMyGroups() async {
    _guard();
    return myGroups;
  }

  @override
  Future<NoticeGroup> setGroupEnabled(String groupId, bool enabled) async {
    _guard();
    final group = groups.firstWhere(
      (item) => item.groupId == groupId,
      orElse: () => NoticeGroup(groupId: groupId),
    );
    return NoticeGroup(
      groupId: group.groupId,
      name: group.name,
      enabled: enabled,
    );
  }

  @override
  Future<NoticeGroup> renameGroup(String groupId, String name) async {
    _guard();
    final group = groups.firstWhere(
      (item) => item.groupId == groupId,
      orElse: () => NoticeGroup(groupId: groupId),
    );
    return NoticeGroup(
      groupId: group.groupId,
      name: name,
      enabled: group.enabled,
    );
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    _guard();
  }

  @override
  Future<void> unbindGroup(String groupId) async {
    _guard();
  }

  @override
  Future<KeywordPrefs> fetchPreferences() async {
    _guard();
    return KeywordPrefs(collect: collectKeywords, filter: filterKeywords);
  }

  @override
  Future<KeywordPrefs> updatePreferences(KeywordPrefs prefs) async {
    _guard();
    collectKeywords = prefs.collect;
    filterKeywords = prefs.filter;
    return prefs;
  }

  @override
  Future<BindCode> requestBindCode({String groupId = ''}) async {
    _guard();
    return BindCode(code: '123456', expiresAt: DateTime.now().add(const Duration(minutes: 10)));
  }

  @override
  Future<CalendarSubscription> fetchCalendarSubscription() async {
    _guard();
    final value = subscription;
    if (value == null) throw const ApiException('服务器未返回订阅链接');
    return value;
  }

  @override
  Future<String> bindEmail({required String email, required String authCode}) async {
    _guard();
    boundEmail = email;
    return email;
  }

  @override
  Future<void> unbindEmail({String email = ''}) async {
    _guard();
    boundEmail = '';
  }
}
