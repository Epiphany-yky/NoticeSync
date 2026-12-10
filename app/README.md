# 通知同步 · Flutter 客户端（`app/`）

QQ 群校园通知自动收集与整理系统的安卓客户端，对应项目文档中「人3 Flutter 前端」的模块任务。
本目录只通过 HTTP 调用后端 REST API，不包含任何后端代码（见 `开发规范.md` 第二节依赖方向）。

## 一、已实现的功能（对照文档）

| 文档要求 | 实现位置 |
|----------|----------|
| 首页三视图：临期（7 天内）、时间线（按日历）、全部（筛选搜索） | `lib/screens/notice_home_screen.dart` |
| 单条通知显示标题 / 时间 / 地点 / 来源 / 状态，可回看原文 | `lib/screens/notice_detail_screen.dart`、`lib/widgets/notice_card.dart` |
| 动作：复制 / 加日历 / 忽略 | `notice_detail_screen.dart`、`lib/services/calendar_service.dart` |
| 日历订阅与 ICS 导出 | `lib/services/ics_builder.dart`、「我的 → 导出 ICS 日历」 |
| 手机号 + 密码注册登录（不登录 QQ） | `lib/screens/login_screen.dart`、`register_screen.dart` |
| 选群与群绑定（6 位绑定码，@机器人 绑定） | `lib/screens/groups_screen.dart` |
| 接入向导（群主把机器人拉进群） | `groups_screen.dart` 顶部「接入向导」 |
| 主动上传页与粘贴识别 | `lib/screens/upload_screen.dart`（`POST /api/parse` → `POST /api/notices`） |
| 待确认区人工闭环（确认 / 修改 / 丢弃） | `lib/screens/pending_screen.dart` |

## 二、目录结构

```text
app/
├── lib/
│   ├── main.dart                # 入口、主题、登录态路由
│   ├── app_config.dart          # 常量（默认服务器地址、七类分类、临期窗口）
│   ├── models/                  # Notice / NoticeGroup / AppUser / ParsedDraft / BindCode
│   ├── services/
│   │   ├── api_client.dart      # 全部 REST 调用（NoticeApi 接口 + ApiClient 实现）
│   │   ├── session_store.dart   # token 与服务器地址持久化
│   │   ├── ics_builder.dart     # ICS（RFC 5545）生成
│   │   └── calendar_service.dart# 加日历、写 ICS 文件、复制
│   ├── state/                   # AppState（ChangeNotifier）+ AppScope（InheritedNotifier）
│   ├── screens/                 # 登录 / 注册 / 首页三视图 / 详情 / 待确认 / 上传 / 群绑定 / 我的
│   ├── widgets/                 # 通知卡片、空态
│   ├── theme/                   # 主题
│   └── utils/                   # 时间、分类样式、三视图筛选规则
└── test/                        # 单元测试 + widget 测试
```

分层：`screens/widgets` → `state` → `services` → `models`，上层不直接发 HTTP，
所有接口调用集中在 `ApiClient`，便于替换与测试。

## 三、运行

```powershell
cd app
flutter pub get
flutter run                 # 连接安卓设备 / 模拟器
```

服务器地址：默认 `http://10.0.2.2:3001`（Android 模拟器访问宿主机的固定地址）。
真机联调时在登录页「服务器设置」或「我的 → 服务器地址」改成电脑的局域网 IP，
例如 `http://192.168.1.10:3001`。后端启动方式见仓库根目录文档（`node server/server.js`）。

## 四、自测（提交前必须通过，见 `开发规范.md` 第五节）

```powershell
cd app
flutter analyze     # 要求 0 issue
flutter test        # 要求全部通过
```

测试覆盖：

- `test/notice_model_test.dart`：后端 JSON ↔ 模型、字段缺省、状态与时间展示；
- `test/notice_filters_test.dart`：临期（7 天）/ 时间线分组 / 全部筛选；
- `test/ics_builder_test.dart`：ICS 结构、本地浮动时间、转义、UTF-8 折行；
- `test/widget_test.dart`：登录校验、登录后三视图渲染、详情页动作按钮。

## 五、依赖的接口（只使用文档中约定的接口）

```text
POST   /api/auth/register      手机号注册
POST   /api/auth/login         手机号登录（返回 token）
GET    /api/groups             机器人已加入的群
GET    /api/groups/mine        我关注的群
POST   /api/groups/bind        申请 6 位绑定码
GET    /api/notices            列表（status / category / keyword）
GET    /api/notices/{id}       详情
GET    /api/notices/{id}/raw   回看原文
PUT    /api/notices/{id}       状态更新、字段修改
DELETE /api/notices/{id}       删除
GET    /api/pending            待确认列表
POST   /api/parse              粘贴文本 → 解析建议（不保存）
POST   /api/notices            主动上传 / 确认入库
```

## 六、尚未包含的部分（与文档一致，属于后续迭代）

- App 本地通知：文档定位为「ICS 订阅为主，App 本地通知为辅」，本迭代先交付 ICS 与系统日历；
- ICS 订阅地址：文档中由服务器生成订阅 URL，当前仓库后端尚无该接口，
  客户端先支持「导出 .ics 文件 + 复制内容」，服务器接口就绪后只需替换导出目标；
- 公众号渠道、去重规则、MySQL 等属于人1 / 人2 模块，不在客户端实现。
