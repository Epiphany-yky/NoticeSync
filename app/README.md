# 通知同步 · Flutter 客户端（`app/`）

QQ 群校园通知自动收集与整理系统的安卓客户端，对应项目文档中「人3 Flutter 前端」的模块任务。
本目录只通过 HTTP 调用后端 REST API，不包含任何后端代码（见 `开发规范.md` 第二节依赖方向）。

## 一、已实现的功能（对照文档）

| 文档要求 | 实现位置 |
|----------|----------|
| 首页三视图：临期（7 天内）、时间线（按日历）、全部（筛选搜索） | `lib/screens/notice_home_screen.dart` |
| 单条通知显示标题 / 时间 / 地点 / 来源 / 状态，可回看原文 | `lib/screens/notice_detail_screen.dart`、`lib/widgets/notice_card.dart` |
| 动作：复制 / 单条加日历 / 忽略 | `notice_detail_screen.dart`、`lib/services/calendar_service.dart` |
| 订阅日历：拿订阅链接 + 一键复制 + 添加指引 | `lib/screens/calendar_subscribe_screen.dart` |
| 相册/下载类高级能力：本地 ICS 导出（一次性快照） | `lib/services/ics_builder.dart`、订阅页「高级」入口 |
| 手机号 + 密码注册登录（不登录 QQ） | `lib/screens/login_screen.dart`、`register_screen.dart` |
| 选群与群绑定（6 位绑定码，@机器人 绑定） | `lib/screens/groups_screen.dart` |
| 邮箱绑定 / 解绑（QQ 邮箱 + 授权码） | `lib/screens/email_bind_screen.dart` |
| 主动上传页与粘贴识别 | `lib/screens/upload_screen.dart`（`POST /api/parse` → `POST /api/notices`） |
| 待确认区人工闭环（确认 / 修改 / 丢弃） | `lib/screens/pending_screen.dart` |
| 401 自动重新登录（清会话、回登录页、只提示一次） | `lib/state/app_state.dart`、`lib/services/api_client.dart` |
| 默认公网地址，用户无需配置 | `lib/app_config.dart` |

## 二、目录结构

```text
app/
├── lib/
│   ├── main.dart                # 入口、主题、登录态路由
│   ├── app_config.dart          # 常量（部署地址、版本号、七类分类、临期窗口）
│   ├── models/                  # Notice / NoticeGroup / AppUser / ParsedDraft / BindCode / CalendarSubscription
│   ├── services/
│   │   ├── api_client.dart      # 全部 REST 调用（NoticeApi 接口 + ApiClient 实现 + 401/403/404 映射）
│   │   ├── session_store.dart   # token、服务器地址、绑定邮箱持久化
│   │   ├── ics_builder.dart     # ICS（RFC 5545）生成
│   │   └── calendar_service.dart# 单条加日历、写 ICS 文件、复制
│   ├── state/                   # AppState（ChangeNotifier）+ AppScope（InheritedNotifier）
│   ├── screens/                 # 登录 / 注册 / 三视图 / 详情 / 待确认 / 上传 / 群绑定 / 邮箱绑定 / 订阅日历 / 我的
│   ├── widgets/                 # 通知卡片、空态
│   ├── theme/                   # 主题
│   └── utils/                   # 时间、分类样式、筛选规则、表单校验
└── test/                        # 单元测试 + widget 测试
```

分层：`screens/widgets` → `state` → `services` → `models`，上层不直接发 HTTP，
所有接口调用集中在 `ApiClient`，便于替换与测试。

## 三、服务器地址（开箱即用）

默认地址在 `lib/app_config.dart`：

```dart
static const String defaultApiBaseUrl = String.fromEnvironment(
  'NOTICESYNC_API_BASE_URL',
  defaultValue: 'http://192.0.2.10:3001', // RFC 5737 占位地址
);
```

人1 部署完成后二选一：

```powershell
# 方式一：直接改 app_config.dart 的 defaultValue 为公网地址
# 方式二：不改代码，打包时注入
flutter build apk --release --dart-define=NOTICESYNC_API_BASE_URL=http://39.108.x.x:3001
```

用户装完 APK 直接就能用；「我的 → 服务器地址」保留为高级入口，文案已改为「一般不用改」。
演示环境用 HTTP，`AndroidManifest.xml` 保留 `android:usesCleartextTraffic="true"`。

## 四、运行与构建

```powershell
cd app
flutter pub get
flutter run                 # 连接安卓设备 / 模拟器

flutter analyze             # 要求 0 issue
flutter test                # 要求全部通过

flutter build apk --release # 发布包（需 Android SDK + 签名配置）
```

发布前把 `pubspec.yaml` 的 `version` 提升（当前 `1.1.0+2`），用签名的 release 包交付，
不要发 debug 包。

## 五、依赖的接口（只使用文档约定的 REST API）

```text
POST   /api/auth/register      手机号注册
POST   /api/auth/login         手机号登录（返回 token）
GET    /api/groups             机器人已加入的群
GET    /api/groups/mine        我关注的群
POST   /api/groups/bind        申请 6 位绑定码
GET    /api/notices            列表（status / category / keyword，按登录用户过滤）
GET    /api/notices/{id}       详情
GET    /api/notices/{id}/raw   回看原文
PUT    /api/notices/{id}       状态更新、字段修改
DELETE /api/notices/{id}       删除
GET    /api/pending            待确认列表（按登录用户过滤）
POST   /api/parse              粘贴文本 → 解析建议（不保存）
POST   /api/notices            主动上传 / 确认入库
GET    /api/calendar/subscribe 订阅 URL（含私有 token）+ 添加指引
GET    /api/calendar/ics       ICS 文本（系统日历拉取，按用户过滤）
POST   /api/email/bind         绑定邮箱（email + auth_code）
DELETE /api/email/unbind       解绑邮箱
```

401 处理：任何接口返回 401 → 清本地会话 → 回登录页 → 提示「登录已过期，请重新登录」；
并发请求同时 401 时只处理一次（`AppState._handleUnauthorized` 用登录态做幂等判断）。

## 六、与后端的约定细节

- 邮箱绑定请求体：`{ "email": "xxx@qq.com", "auth_code": "16 位授权码" }`；
  成功返回里若带 `email` 字段以其为准，否则用输入的邮箱。
- 订阅接口返回字段容错：`url` / `subscribe_url` / `ics_url` 均可，
  指引支持 `instructions` 数组或 `guide` 文本。
- 邮箱绑定状态目前只存本机（后端暂无「查询绑定状态」接口）；
  后端补 `GET /api/email/status` 后，只需在 `AppState.bootstrap` 里多一次调用。

## 七、尚未包含的部分

- App 本地通知：文档定位为「ICS 订阅为主，本地通知为辅」，本迭代未做；
- 邮箱绑定状态查询接口：同上，等后端提供；
- 公众号渠道、去重规则、MySQL 等属于人1 / 人2 模块，不在客户端实现。
