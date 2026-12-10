/// 收集偏好：`GET/PUT /api/preferences` 返回的关键词配置。
///
/// - `collect`：收集关键词（白名单，配置后只收命中项）
/// - `filter`：过滤关键词（命中即丢弃）
class KeywordPrefs {
  const KeywordPrefs({this.collect = const <String>[], this.filter = const <String>[]});

  final List<String> collect;
  final List<String> filter;

  factory KeywordPrefs.fromJson(Map<String, dynamic> json) {
    List<String> read(String key) {
      final value = json[key];
      if (value is! List) return const <String>[];
      return value.map((item) => item.toString().trim()).where((item) => item.isNotEmpty).toList();
    }

    return KeywordPrefs(collect: read('collect'), filter: read('filter'));
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'collect': collect,
    'filter': filter,
  };
}
