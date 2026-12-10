# NoticeSync

NoticeSync 是一个校园通知聚合系统，目标是把散落在 QQ 群和邮箱里的考试、比赛、讲座等信息整理成结构化通知，审核后在同一个看板展示。

## 当前进度

- QQ 群已有采集和解析原型。QQ 邮箱已实现命令行收件检查，以及按 UID 手动导入单封邮件。
- 已用真实 QQ 邮箱完成授权登录、测试邮件查找、正文解析和待确认入库，并通过待确认接口核对了正文。另用模拟邮件验证了重复导入和服务重启后的去重。
- 网页邮箱绑定、持续同步、多用户邮箱管理和审核界面属于下一阶段。现有 REST API 可以用于前端联调。

## QQ 邮箱授权

1. 登录 QQ 邮箱网页版，从右上角头像进入 **设置 → 账号与安全 → 安全设置**。
2. 开启包含 IMAP 的第三方客户端服务，点击 **生成授权码**，按 QQ 邮箱提示完成身份验证。
3. 在 NoticeSync 的命令行提示中输入**完整邮箱地址**和**客户端授权码**。QQ 密码或扫码验证在 QQ 邮箱官方页面完成。

后端用授权码通过 TLS 连接 `imap.qq.com:993`，以只读方式打开收件箱。用户可以到 QQ 邮箱的 **设置 → 账号与安全 → 设备管理 → 授权码管理**，将该授权码设为失效。 [QQ 邮箱官方说明](https://help.mail.qq.com/detail/106/985)

## 本地演示

以下命令在 Windows PowerShell 和 Node.js 22 下验证过。在仓库根目录打开 PowerShell，安装依赖并启动通知服务。

```powershell
Set-Location .\qq-demo
npm ci
node server.js
```

向已授权的邮箱发送测试邮件，主题使用 `【测试】校园讲座通知`。正文可以写「12 月 18 日 19:00，在图书馆报告厅举办校园讲座。」从仓库根目录另开一个 PowerShell 窗口，运行收件检查。

```powershell
Set-Location .\qq-demo
npm run check:qq-mail
```

根据提示输入邮箱地址和授权码。授权码输入时会被遮盖。命令只检查最近 50 封邮件的邮件头，找到匹配主题后会输出 UID。使用实际返回的 UID 执行导入，下面的 `137` 仅作示例。

```powershell
npm run import:qq-mail -- -Uid 137
```

使用其他测试主题时，给两个命令都指定完整主题。

```powershell
npm run check:qq-mail -- -Subject '自定义测试主题'
npm run import:qq-mail -- -Uid 137 -Subject '自定义测试主题'
```

导入命令会核对邮件主题，单封邮件大小上限为 512 KiB。程序在本地提取主题、类别、时间、地点和正文文本，通过 `POST /api/notices` 保存为 `pending`。已有相同来源标识时，接口返回原记录并保留已有的人工修改和审核状态。

导入完成后，可以在 [本机待确认列表（JSON）](http://127.0.0.1:3001/api/pending) 查看结果。

## 前端对接建议

NoticeSync 的账号登录用于确认系统用户身份。绑定 QQ 邮箱用于授权后端读取该用户指定的邮箱。第一版可在受控演示环境中由管理员配置一个项目专用邮箱。个人自助绑定需要先明确账号身份、邮箱归属和访问权限。

| 页面 | 建议的交互 |
| --- | --- |
| 数据源设置 | 填写完整邮箱地址和授权码，提供连接验证、重新授权和解绑。连接后显示脱敏邮箱及状态，如未绑定、验证中、已绑定或授权失效。 |
| 待确认列表 | 通过 `GET /api/pending` 查询候选通知。显示「QQ 邮箱」来源及解析字段，通过 `PUT /api/notices/:id` 修改、发布或丢弃。 |
| 通知看板 | 通过 `GET /api/notices?status=published` 查询已发布内容。列表统一显示 QQ 群和邮箱通知，标明来源。 |

正式部署时，前端通过 HTTPS 提交授权码。需要持续同步时，由后端加密保存凭证，前端只接收连接状态，避免在浏览器存储或日志里保留授权码。解绑后停止同步并删除系统内保存的凭证。

## 邮箱接入改动

| 变更 | 文件 | 内容 |
| --- | --- | --- |
| 新增 | [check_qq_mail.js](qq-demo/check_qq_mail.js) | 只读检查收件箱、按 UID 读取邮件、本地解析并提交到通知 API。 |
| 新增 | [check_qq_mail.ps1](qq-demo/check_qq_mail.ps1) | PowerShell 入口，提示输入邮箱和授权码。 |
| 新增 | [package.json](qq-demo/package.json)、[package-lock.json](qq-demo/package-lock.json) | 定义检查与导入命令，锁定 ImapFlow 和 MailParser 依赖。 |
| 修改 | [server.js](qq-demo/server.js) | 支持邮件来源标识、待确认入库和重复导入去重，修复通知列表筛选。 |
| 修改 | [parser.js](qq-demo/parser.js) | 改进「在某地举办」等表述中的地点提取。 |
| 修改 | [工作日志.md](工作日志.md) | 记录 QQ 邮箱联调步骤、通知字段和接口行为。 |

通知数据写入 `qq-demo/data/notices.jsonl`。依赖目录 `node_modules` 和本地运行数据已被 [Git 忽略](.gitignore)。共享仓库时，提交源码、文档、`package.json` 和 `package-lock.json` 即可。
