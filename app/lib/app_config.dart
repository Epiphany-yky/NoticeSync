/// 全局常量。
///
/// 客户端只通过文档中约定的 REST API 与后端通信（见 `项目计划.md` 第三节、
/// `工作日志.md` 接口规范），因此服务器地址是可配置项。
class AppConfig {
  AppConfig._();

  /// App 名称（显示在标题栏与系统任务列表）。
  static const String appName = '通知同步';

  /// 副标题，用于登录页与关于页。
  static const String appSlogan = 'QQ 群校园通知自动收集与整理系统';

  /// 默认服务器地址：Android 模拟器访问宿主机 127.0.0.1 的固定映射地址。
  /// 真机联调时在「我的 → 服务器地址」改成局域网 IP 或公网地址。
  static const String defaultApiBaseUrl = 'http://10.0.2.2:3001';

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
