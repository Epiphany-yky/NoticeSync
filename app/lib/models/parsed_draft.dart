/// `POST /api/parse` 返回的解析建议，不落库。
///
/// 字段与后端 `parsed` 对象一致，只做展示与回填，最终入库仍由
/// `POST /api/notices` 完成（见 `工作日志.md` 接口规范）。
class ParsedDraft {
  const ParsedDraft({
    this.category = '',
    this.title = '',
    this.timeText = '',
    this.startTime = '',
    this.endTime = '',
    this.location = '',
    this.confidence = '',
    this.publisher = '',
  });

  final String category;
  final String title;
  final String timeText;
  final String startTime;
  final String endTime;
  final String location;
  final String confidence;
  final String publisher;

  factory ParsedDraft.fromJson(Map<String, dynamic> json) {
    String read(String key) => (json[key] ?? '').toString();
    return ParsedDraft(
      category: read('category'),
      title: read('title'),
      timeText: read('time_text'),
      startTime: read('start_time'),
      endTime: read('end_time'),
      location: read('location'),
      confidence: read('confidence'),
      publisher: read('publisher'),
    );
  }

  /// 置信度中文说明，用于「识别结果」提示。
  String get confidenceLabel => switch (confidence) {
    'high' => '高置信度，可直接确认',
    'medium' => '中置信度，建议核对',
    'low' => '低置信度，请手动核对',
    _ => '置信度未知',
  };

  ParsedDraft copyWith({
    String? category,
    String? title,
    String? timeText,
    String? startTime,
    String? endTime,
    String? location,
    String? confidence,
    String? publisher,
  }) {
    return ParsedDraft(
      category: category ?? this.category,
      title: title ?? this.title,
      timeText: timeText ?? this.timeText,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      location: location ?? this.location,
      confidence: confidence ?? this.confidence,
      publisher: publisher ?? this.publisher,
    );
  }
}
