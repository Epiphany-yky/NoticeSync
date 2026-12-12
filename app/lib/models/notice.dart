import '../utils/date_time_utils.dart';

/// 通知领域模型，字段与 `项目计划.md`「统一数据格式」一一对应。
class Notice {
  const Notice({
    required this.id,
    required this.category,
    required this.title,
    this.publisher = '',
    this.content = '',
    this.timeText = '',
    this.startTime = '',
    this.endTime = '',
    this.location = '',
    this.source = '',
    this.confidence = '',
    this.status = statusPending,
    this.createdAt = '',
    this.updatedAt = '',
  });

  /// 状态常量，与后端 `status` 字段取值一致：pending / published / discarded。
  static const String statusPending = 'pending';
  static const String statusPublished = 'published';
  static const String statusDiscarded = 'discarded';

  /// 置信度常量：high / medium / low。
  static const String confidenceHigh = 'high';
  static const String confidenceMedium = 'medium';
  static const String confidenceLow = 'low';

  final String id;
  final String category;
  final String title;
  final String publisher;
  final String content;
  final String timeText;
  final String startTime;
  final String endTime;
  final String location;
  final String source;
  final String confidence;
  final String status;
  final String createdAt;
  final String updatedAt;

  factory Notice.fromJson(Map<String, dynamic> json) {
    String read(String key) {
      final value = json[key];
      if (value == null) return '';
      return value.toString();
    }

    return Notice(
      id: read('id'),
      category: read('category'),
      title: read('title'),
      publisher: read('publisher'),
      content: read('content'),
      timeText: read('time_text'),
      startTime: read('start_time'),
      endTime: read('end_time'),
      location: read('location'),
      source: read('source'),
      confidence: read('confidence'),
      status: read('status').isEmpty ? statusPending : read('status'),
      createdAt: read('created_at'),
      updatedAt: read('updated_at'),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'category': category,
    'title': title,
    'publisher': publisher,
    'content': content,
    'time_text': timeText,
    'start_time': startTime,
    'end_time': endTime,
    'location': location,
    'source': source,
    'confidence': confidence,
    'status': status,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  Notice copyWith({
    String? id,
    String? category,
    String? title,
    String? publisher,
    String? content,
    String? timeText,
    String? startTime,
    String? endTime,
    String? location,
    String? source,
    String? confidence,
    String? status,
    String? createdAt,
    String? updatedAt,
  }) {
    return Notice(
      id: id ?? this.id,
      category: category ?? this.category,
      title: title ?? this.title,
      publisher: publisher ?? this.publisher,
      content: content ?? this.content,
      timeText: timeText ?? this.timeText,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      location: location ?? this.location,
      source: source ?? this.source,
      confidence: confidence ?? this.confidence,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  DateTime? get startAt => parseNoticeTime(startTime);

  DateTime? get endAt => parseNoticeTime(endTime);

  DateTime? get createdAtAt => parseNoticeTime(createdAt);

  /// 排序与「临期」判断使用的参考时间：开始时间 → 结束时间 → 入库时间。
  DateTime? get referenceTime => startAt ?? endAt ?? createdAtAt;

  /// 「临期」判断与排序使用的截止时间：结束时间 → 开始时间 → 入库时间。
  DateTime? get deadlineTime => endAt ?? startAt ?? createdAtAt;

  bool get isPending => status == statusPending;

  bool get isPublished => status == statusPublished;

  bool get isDiscarded => status == statusDiscarded;

  /// 时间展示优先级：time_text（后端/AI 解析出的原文时间）→ 结构化时间。
  String get timeLabel {
    if (timeText.trim().isNotEmpty) return timeText.trim();
    final start = startAt;
    if (start == null) return '时间待定';
    final end = endAt;
    if (end == null) return formatMonthDayTime(start);
    return '${formatMonthDayTime(start)} - ${formatMonthDayTime(end)}';
  }

  String get sourceLabel => switch (source) {
    'qq' => 'QQ 群',
    'upload' => '主动上传',
    'email' => '邮箱',
    'official_account' => '公众号',
    '' => '未知来源',
    _ => source,
  };

  String get statusLabel => switch (status) {
    statusPending => '待确认',
    statusPublished => '已发布',
    statusDiscarded => '已忽略',
    _ => status,
  };

  String get confidenceLabel => switch (confidence) {
    confidenceHigh => '高置信度',
    confidenceMedium => '中置信度',
    confidenceLow => '低置信度',
    _ => '未知',
  };
}
