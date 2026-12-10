/// 全局常量。
///
/// 客户端只通过文档中约定的 REST API 与后端通信（见 `项目计划.md` 第三节、
/// `工作日志.md` 接口规范），因此服务器地址是可配置项。
class AppConfig {
  AppConfig._();

  /// App 名称（显示在标题栏与系统任务列表）。
  static const String appName = '通知同步';

  /// 当前版本（与 `pubspec.yaml` 保持一致，便于「关于」页展示）。
  static const String appVersion = '1.1.0';

  /// 副标题，用于登录页与关于页。
  static const String appSlogan = 'QQ 群校园通知自动收集与整理系统';

  /// 官方机器人的 QQ 号，群绑定向导里直接展示给用户。
  static const String robotQQ = '4011198964';

  /// 后端地址：部署在阿里云，手机直接用这个地址，用户无需配置。
  ///
  /// `192.0.2.x` 是 RFC 5737 的文档专用地址，仅作占位，不会被真实访问。
  /// 人1 部署完成后二选一改成真实公网地址：
  /// 1. 直接改这里的 defaultValue，例如 `http://39.108.x.x:3001`；
  /// 2. 不改代码，打包时用
  ///    `flutter build apk --dart-define=NOTICESYNC_API_BASE_URL=http://39.108.x.x:3001`。
  static const String defaultApiBaseUrl = String.fromEnvironment(
    'NOTICESYNC_API_BASE_URL',
    defaultValue: 'http://192.0.2.10:3001',
  );

  /// 接口超时时间。
  static const Duration requestTimeout = Duration(seconds: 15);

  /// 文档规定的七类通知分类，顺序与 `项目计划.md` 一致。
  static const List<String> categories = <String>[
    '学业考试类',
    '学科竞赛类',
    '文体活动类',
    '奖助评定类',
    '管理公示类',
    '征集招新类',
    '讲座宣讲类',
  ];

  /// 「临期」视图的时间窗口：7 天内截止 / 开始。
  static const int upcomingWindowDays = 7;
}
