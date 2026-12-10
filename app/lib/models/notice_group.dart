/// 机器人已加入的群 / 用户已绑定的群（`GET /api/groups`、`GET /api/groups/mine`）。
class NoticeGroup {
  const NoticeGroup({
    required this.groupId,
    this.name = '',
    this.boundAt = '',
  });

  final String groupId;
  final String name;

  /// 仅 `/api/groups/mine` 返回，ISO 时间字符串。
  final String boundAt;

  factory NoticeGroup.fromJson(Map<String, dynamic> json) {
    String read(String key) => (json[key] ?? '').toString();
    return NoticeGroup(
      groupId: read('group_id'),
      name: read('name'),
      boundAt: read('bound_at'),
    );
  }

  /// 群名可能为空（机器人入群时拿不到群名），用群号兜底。
  String get displayName => name.trim().isEmpty ? '群 $groupId' : name.trim();
}
